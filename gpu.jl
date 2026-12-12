using TrafficIntersection, TwinSim, CUDA, Statistics, Test
CUDA.functional() || error("No usable NVIDIA CUDA GPU; check drivers and CUDA.versioninfo()")
CUDA.allowscalar(false)
CUDA.versioninfo()
println("Julia ",VERSION," | CPU ",Sys.CPU_NAME," | threads ",Threads.nthreads())
backends = (CPUBackend(), CUDADevice())
function execute(n,steps,backend; kwargs...)
    m = Intersection(;lane_cells=n,kwargs...)
    run!(m;steps,backend)
    return m
end
@testset "CPU/GPU equivalence" begin
    for n in (1,2,20,257), seed in (17,42)
        a = Intersection(lane_cells=n,seed=seed)
        b = Intersection(lane_cells=n,seed=seed)
        for steps in (1,2,61,100)
            run!(a;steps,backend=backends[1]); run!(b;steps,backend=backends[2])
            @test state(a) == state(b)
            @test traffic_metrics(a) == traffic_metrics(b)
            @test simulated_time(a) == simulated_time(b)
        end
    end
    a = execute(2,13,backends[1];green_ns=2,green_ew=2,clearance=1,
        arrivals=t->t==0 ? (2,1,1,1) : (0,0,0,0))
    b = execute(2,13,backends[2];green_ns=2,green_ew=2,clearance=1,
        arrivals=t->t==0 ? (2,1,1,1) : (0,0,0,0))
    @test state(a)==state(b)
    @test traffic_metrics(a)==traffic_metrics(b)
    @test traffic_metrics(b).departed==5
    @test traffic_metrics(b).delay_s==20.0
end
out = joinpath(@__DIR__,"..","results")
mkpath(out)
open(joinpath(out,"benchmark_gpu.csv"),"w") do io
    println(io,"lane_cells,steps,cpu_s,cpu_mad_s,gpu_s,gpu_mad_s,speedup")
    for n in (20,256,4096,65536)
        steps=600
        a=execute(n,steps,backends[1];seed=42)
        b=execute(n,steps,backends[2];seed=42)
        @assert state(a)==state(b) && traffic_metrics(a)==traffic_metrics(b)
        times = map(backends) do backend
            [begin
                m=Intersection(lane_cells=n,seed=42)
                @elapsed run!(m;steps,backend)
            end for _ in 1:11]
        end
        c,g=median.(times)
        cm,gm=map(t->median(abs.(t .- median(t))),times)
        row=join((n,steps,c,cm,g,gm,c/g),",")
        println(io,row); flush(io); println(row)
    end
end
