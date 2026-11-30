using TwinSim: run!

"""Run one independent scenario with a fresh model and its own RNG."""
function simulate_scenario(config::NamedTuple; steps::Int=3600)
    model = Intersection(; config...)
    run!(model; backend=CPUBackend(), steps=steps)
    return traffic_metrics(model)
end

"""Execute independent scenarios, preserving their input order."""
function run_scenarios(configs::AbstractVector{<:NamedTuple}; steps::Int=3600, parallel::Bool=false)
    results = Vector{NamedTuple}(undef, length(configs))
    if parallel
        Threads.@threads :dynamic for i in eachindex(configs)
            results[i] = simulate_scenario(configs[i]; steps=steps)
        end
    else
        for i in eachindex(configs)
            results[i] = simulate_scenario(configs[i]; steps=steps)
        end
    end
    return results
end
