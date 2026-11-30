using Test
using TrafficIntersection
using TwinSim

@testset "Known intersection trajectory" begin
    m = Intersection(lane_cells = 2, green_ns = 2, green_ew = 2, clearance = 1,
                     arrivals = t -> t == 0 ? (2, 1, 1, 1) : (0, 0, 0, 0))
    @test check_model_interface(m; verbose = false)
    @test [signal_phase(m, k) for k in 0:6] ==
          [:ns, :ns, :all_red, :ew, :ew, :all_red, :ns]

    expected_departures = [0, 0, 0, 2, 2, 2, 4, 4, 4, 4, 4, 4, 5]
    for (k, expected) in enumerate(expected_departures)
        result = run!(m; steps = 1, backend = CPUBackend())
        metrics = traffic_metrics(m)
        @test result.steps == 1
        @test simulated_time(m) == k
        @test metrics.departed == expected
        @test metrics.generated == metrics.departed + metrics.pending + metrics.on_road == 5
        @test result.total_state == metrics.on_road
        if k == 1
            @test state(m)[:, 1] == [1, 0]
            @test metrics.pending == 1
        elseif k == 2
            @test state(m)[:, 1] == [0, 1]
        elseif k == 3
            @test state(m)[:, 1] == [1, 1]
            @test metrics.by_direction.queued == (north = 1, south = 1, east = 1, west = 1)
        elseif k == 4
            @test metrics.by_direction.departed == (north = 0, south = 0, east = 1, west = 1)
        end
    end

    metrics = traffic_metrics(m)
    @test all(iszero, state(m))
    @test metrics.by_direction.delay_s == (north = 14.0, south = 4.0, east = 1.0, west = 1.0)
    @test metrics.by_direction.peak_queue == (north = 2, south = 1, east = 1, west = 1)
    @test metrics.delay_s == 20.0
    @test metrics.mean_delay_per_arrival_s == 4.0
    @test metrics.throughput_veh_per_hour ≈ 5 * 3600 / 13
end

@testset "Boundary cases and repeatability" begin
    empty = Intersection(lane_cells = 1, dt = 0.5, clearance = 0, rates = (0, 0, 0, 0))
    @test traffic_metrics(empty).throughput_veh_per_hour == 0
    run!(empty; steps = 8)
    @test simulated_time(empty) == 4
    @test traffic_metrics(empty).mean_delay_per_arrival_s == 0
    @test traffic_metrics(empty).generated == 0

    single = Intersection(lane_cells = 1, dt = 0.5, green_ns = 1, green_ew = 1,
                          clearance = 0,
                          arrivals = t -> t == 0 ? (1, 0, 0, 0) : (0, 0, 0, 0))
    run!(single; steps = 2)
    @test traffic_metrics(single).departed == 0
    @test traffic_metrics(single).delay_s == 0.5
    run!(single; steps = 1)
    @test traffic_metrics(single).departed == 1

    a, b = Intersection(seed = 17), Intersection(seed = 17)
    run!(a; steps = 100)
    run!(b; steps = 40)
    run!(b; steps = 60)
    @test state(a) == state(b)
    @test traffic_metrics(a) == traffic_metrics(b)
    @test traffic_metrics(a).generated > 0

    @test_throws ArgumentError Intersection(dt = Inf)
    @test_throws ArgumentError Intersection(lane_cells = 0)
    @test_throws ArgumentError Intersection(green_ns = 0)
    @test_throws ArgumentError Intersection(clearance = -1)
    @test_throws ArgumentError Intersection(rates = (-1, 0, 0, 0))
    @test_throws ArgumentError Intersection(dt = 2, rates = (1801, 0, 0, 0))

    invalid = Intersection(arrivals = t -> t == 0 ? (1, 0, 0, 0) : (0, 0, 0, -1))
    @test_throws ArgumentError run!(invalid; steps = 2)
    @test simulated_time(invalid) == 1
    @test traffic_metrics(invalid).generated == 1
    @test sum_state(invalid) == 1
end

@testset "Independent scenario execution" begin
    configs = [(lane_cells=20, rates=(540,480,360,360), seed=i,
                green_ns=30, green_ew=25) for i in 1:16]
    serial = run_scenarios(configs; steps=600)
    threaded = run_scenarios(configs; steps=600, parallel=true)
    @test serial == threaded
    @test serial == run_scenarios(configs; steps=600, parallel=true)
    @test all(r -> r.generated == r.departed + r.pending + r.on_road, threaded)
    @test isempty(run_scenarios(configs[1:0]; parallel=true))
end
