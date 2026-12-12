# Portable device implementation; included inside TrafficIntersection.
import TwinSim: KernelBackend, move_to_device, sync_state!
import KernelAbstractions as KA
using KernelAbstractions: @kernel, @index

# Each work item owns one output cell and one stopped flag.
@kernel function intersection_cells!(next, stopped, old, pending, ns, ew, n)
    i, d = @index(Global, NTuple)
    @inbounds begin
        green = d <= 2 ? ns : ew
        occupied = old[i,d] != 0
        moves = occupied && (i == n ? green : old[i+1,d] == 0)
        stays = occupied && !moves
        enters = i == 1 ? (!occupied && pending[d] > 0) :
                            (old[i-1,d] != 0 && !occupied)
        next[i,d] = stays || enters
        stopped[i,d] = stays
    end
end

# One work item per direction; no atomics or concurrent writes.
@kernel function intersection_metrics!(pending, departed, queued, peak, delay,
                                       old, stopped, ns, ew, n)
    d = @index(Global, Linear)
    @inbounds begin
        green = d <= 2 ? ns : ew
        departed[d] += (old[n,d] != 0 && green)
        pending[d] -= (old[1,d] == 0 && pending[d] > 0)
        q = pending[d]
        for i in 1:n
            q += Int(stopped[i,d])
        end
        queued[d] = q
        peak[d] = max(peak[d], q)
        delay[d] += q
    end
end

# GPU arrays need not be Matrix/Vector; the original host model stays unchanged.
mutable struct DeviceIntersection{M,V,S,H} <: AbstractModel
    occupied::M
    next::M
    stopped::S
    pending::V
    departed::V
    queued::V
    peak_queue::V
    delay_steps::V
    host::H
end
state(m::DeviceIntersection) = m.occupied
timestep(m::DeviceIntersection) = timestep(m.host)
clock(m::DeviceIntersection) = clock(m.host)
bytes_per_cell(::DeviceIntersection) = 2 * sizeof(UInt8)
flops_per_cell(::DeviceIntersection) = 0


function move_to_device(m::Intersection, device)
    upload(a) = begin
        buf = KA.allocate(device, eltype(a), size(a)...)
        copyto!(buf, a)
        buf
    end

    occupied = upload(m.occupied)

    next = KA.allocate(
        device, eltype(m.occupied), size(m.occupied)...
    )

    stopped = KA.allocate(
        device, eltype(m.occupied), size(m.occupied)...
    )

    pending = upload(m.pending)
    departed = upload(m.departed)
    queued = upload(m.queued)
    peak_queue = upload(m.peak_queue)
    delay_steps = upload(m.delay_steps)

    shadow = deepcopy(m)
    shadow.clock = m.clock

    KA.synchronize(device)

    gpu_model = DeviceIntersection(
        occupied,
        next,
        stopped,
        pending,
        departed,
        queued,
        peak_queue,
        delay_steps,
        shadow
    )

    return gpu_model,
           sizeof(m.occupied) + 5 * sizeof(m.pending)
end

function sync_state!(m::Intersection, g::DeviceIntersection)
    KA.synchronize(KA.get_backend(g.occupied))
    copyto!(m.occupied,g.occupied)
    for name in (:pending,:departed,:queued,:peak_queue,:delay_steps)
        copyto!(getproperty(m,name),getproperty(g,name))
    end
    m.generated .= g.host.generated
    m.steps = g.host.steps
    m.rng = copy(g.host.rng)
    return sizeof(m.occupied) + 5*sizeof(m.pending)
end

function step!(backend::KernelBackend, g::DeviceIntersection, t)
    device = backend.device
    h = g.host
    incoming = arrival_counts(h,t)
    # Host-side arrival generation preserves the exact original RNG stream.
    copyto!(h.pending,g.pending)
    KA.synchronize(device)
    pending = ntuple(d -> Base.Checked.checked_add(h.pending[d],incoming[d]),4)
    generated = ntuple(d -> Base.Checked.checked_add(h.generated[d],incoming[d]),4)
    h.pending .= pending
    h.generated .= generated
    copyto!(g.pending,h.pending)
    KA.synchronize(device)
    phase = signal_phase(h)
    n = size(g.occupied,1)
    intersection_cells!(device,(64,1))(g.next,g.stopped,g.occupied,g.pending,
        phase === :ns,phase === :ew,n; ndrange=(n,4))
    KA.synchronize(device)
    intersection_metrics!(device,4)(g.pending,g.departed,g.queued,g.peak_queue,
        g.delay_steps,g.occupied,g.stopped,phase === :ns,phase === :ew,n; ndrange=4)
    KA.synchronize(device)
    g.occupied,g.next = g.next,g.occupied
    h.steps += 1
    return g
end

# TwinSim uses the host model directly for KernelBackend() on CPU.
function step!(backend::KernelBackend, m::Intersection, t)
    g,_ = move_to_device(m,backend.device)
    step!(backend,g,t)
    sync_state!(m,g)
    return m
end
