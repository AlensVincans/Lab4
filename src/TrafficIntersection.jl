module TrafficIntersection

using Random: Xoshiro, rand
using TwinSim: AbstractModel, CPUBackend
import TwinSim: state, timestep, clock, step!, bytes_per_cell, flops_per_cell

export Intersection, DIRECTIONS, signal_phase, traffic_metrics

const DIRECTIONS = (:north, :south, :east, :west)

mutable struct Intersection{A} <: AbstractModel
    occupied::Matrix{UInt8}
    next::Matrix{UInt8}
    dt::Float64
    clock::Base.RefValue{Float64}
    steps::Int
    green_ns::Int
    green_ew::Int
    clearance::Int
    cycle::Int
    probabilities::NTuple{4,Float64}
    arrivals::A
    rng::Xoshiro
    pending::Vector{Int}
    generated::Vector{Int}
    departed::Vector{Int}
    queued::Vector{Int}
    peak_queue::Vector{Int}
    delay_steps::Vector{Int}
end

"""
    Intersection(; lane_cells=20, dt=1.0, green_ns=30, green_ew=30,
                   clearance=2, rates=(360,360,360,360), seed=42, arrivals=nothing)

Phase durations are in steps. Rates are vehicles per hour in N, S, E, W order.
An optional callable `arrivals(t)` replaces random generation and must return
four nonnegative integer counts for the step starting at time `t` in seconds.
"""
function Intersection(; lane_cells::Int = 20, dt::Real = 1.0,
                      green_ns::Int = 30, green_ew::Int = 30, clearance::Int = 2,
                      rates::NTuple{4,Real} = (360, 360, 360, 360),
                      seed::Integer = 42, arrivals = nothing)
    seconds = Float64(dt)
    isfinite(seconds) && seconds > 0 || throw(ArgumentError("dt must be finite and positive"))
    lane_cells > 0 || throw(ArgumentError("lane_cells must be positive"))
    green_ns > 0 && green_ew > 0 && clearance >= 0 ||
        throw(ArgumentError("green durations must be positive and clearance nonnegative"))
    cycle = Base.Checked.checked_add(Base.Checked.checked_add(green_ns, green_ew),
                                     Base.Checked.checked_mul(2, clearance))
    probabilities = map(rate -> Float64(rate) / 3600 * seconds, rates)
    all(p -> 0 <= p <= 1, probabilities) ||
        throw(ArgumentError("each rate must be finite, nonnegative and at most 3600 / dt"))
    occupied = zeros(UInt8, lane_cells, 4)
    return Intersection(occupied, similar(occupied), seconds, Ref(0.0), 0,
                        green_ns, green_ew, clearance, cycle, probabilities,
                        arrivals, Xoshiro(seed), ntuple(_ -> zeros(Int, 4), 6)...)
end

state(m::Intersection) = m.occupied
timestep(m::Intersection) = m.dt
clock(m::Intersection) = m.clock
bytes_per_cell(::Intersection) = 2 * sizeof(UInt8)
flops_per_cell(::Intersection) = 0

"""Signal for the next step, or for a supplied zero-based step index."""
function signal_phase(m::Intersection, step::Integer = m.steps)
    position = mod(step, m.cycle)
    position < m.green_ns && return :ns
    position -= m.green_ns
    position < m.clearance && return :all_red
    position -= m.clearance
    return position < m.green_ew ? :ew : :all_red
end

function arrival_counts(m::Intersection{Nothing}, t)
    return ntuple(d -> Int(rand(m.rng) < m.probabilities[d]), 4)
end

function arrival_counts(m::Intersection, t)
    counts = m.arrivals(t)
    counts isa NTuple{4,Integer} && all(x -> 0 <= x <= typemax(Int), counts) ||
        throw(ArgumentError("arrivals(t) must return four nonnegative integer counts"))
    return map(Int, counts)
end

function step!(::CPUBackend, m::Intersection, t)
    incoming = arrival_counts(m, t)
    # Validate additions before modifying any lane, including a custom arrival surge.
    pending = ntuple(d -> Base.Checked.checked_add(m.pending[d], incoming[d]), 4)
    generated = ntuple(d -> Base.Checked.checked_add(m.generated[d], incoming[d]), 4)
    phase = signal_phase(m)
    last_cell = size(m.occupied, 1)
    for d in 1:4
        green = d <= 2 ? phase === :ns : phase === :ew
        at_stop = m.occupied[last_cell, d] != 0
        m.departed[d] += at_stop && green
        stays_ahead = at_stop && !green
        ahead_free = !at_stop
        stopped = Int(stays_ahead)

        # Scan backwards while consulting only the old occupancy.
        for cell in (last_cell - 1):-1:1
            occupied = m.occupied[cell, d] != 0
            moves = occupied && ahead_free
            m.next[cell + 1, d] = stays_ahead || moves
            stays_ahead = occupied && !moves
            stopped += stays_ahead
            ahead_free = !occupied
        end

        admit = ahead_free && pending[d] > 0
        m.next[1, d] = stays_ahead || admit
        m.pending[d] = pending[d] - admit
        m.generated[d] = generated[d]
        m.queued[d] = stopped + m.pending[d]
        m.peak_queue[d] = max(m.peak_queue[d], m.queued[d])
        m.delay_steps[d] += m.queued[d]
    end
    m.occupied, m.next = m.next, m.occupied
    m.steps += 1
    return m
end

"""Snapshot of per-direction and aggregate traffic metrics after the last completed step."""
function traffic_metrics(m::Intersection)
    labels(values) = NamedTuple{DIRECTIONS}(Tuple(values))
    on_road = ntuple(d -> count(!iszero, view(m.occupied, :, d)), 4)
    elapsed_s = m.steps * m.dt
    generated = sum(m.generated)
    departed = sum(m.departed)
    delay_s = sum(m.delay_steps) * m.dt
    return (; elapsed_s, generated, departed, on_road = sum(on_road),
            pending = sum(m.pending), queued = sum(m.queued), delay_s,
            mean_delay_per_arrival_s = generated == 0 ? 0.0 : delay_s / generated,
            throughput_veh_per_hour = elapsed_s == 0 ? 0.0 : departed / elapsed_s * 3600,
            by_direction = (; generated = labels(m.generated), departed = labels(m.departed),
                            on_road = labels(on_road), pending = labels(m.pending),
                            queued = labels(m.queued), peak_queue = labels(m.peak_queue),
                            delay_s = labels(m.dt .* m.delay_steps)))
end

include("scenarios.jl")
export simulate_scenario, run_scenarios

include("gpu.jl")

end
