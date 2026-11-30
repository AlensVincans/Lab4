using TrafficIntersection

# Median and median absolute deviation without additional dependencies.
function med(xs)
    ys = sort(xs); n = length(ys)
    isodd(n) ? ys[(n+1)÷2] : (ys[n÷2]+ys[n÷2+1])/2
end
function measure(f; repeats=11)
    f() # JIT warm-up
    times = [@elapsed f() for _ in 1:repeats]
    m = med(times)
    return m, med(abs.(times .- m))
end

out = isempty(ARGS) ? "results" : ARGS[1]
mkpath(out)
p = Threads.nthreads()
file = joinpath(out, "threads_$(p).csv")
open(file, "w") do io
    println(io, "threads,scenarios,lane_cells,steps,serial_s,serial_mad_s,parallel_s,parallel_mad_s,speedup,efficiency,scenarios_per_s")
    for n in (16,64,256), cells in (20,100)
        steps = 3600
        configs = [(lane_cells=cells, rates=(540,480,360,360), seed=i,
                    green_ns=30, green_ew=25) for i in 1:n]
        serial() = run_scenarios(configs; steps=steps)
        parallel() = run_scenarios(configs; steps=steps, parallel=true)
        @assert serial() == parallel()
        ts, ms = measure(serial)
        tp, mp = measure(parallel)
        s = ts/tp
        println(io, join((p,n,cells,steps,ts,ms,tp,mp,s,s/p,n/tp), ','))
        flush(io)
    end
end
open(joinpath(out,"environment_$(p).txt"),"w") do io
    println(io,"Julia: ",VERSION,"\nCPU: ",Sys.CPU_NAME,"\nLogical CPUs: ",Sys.CPU_THREADS,"\nJulia threads: ",p)
end
println("Saved ",file)
