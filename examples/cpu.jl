using TrafficIntersection
using TwinSim

model = Intersection(rates = (540, 480, 360, 360), seed = 42)
check_model_interface(model) || error("Incomplete TwinSim model interface")
result = run!(model; backend = CPUBackend(), steps = 600)
show(stdout, MIME"text/plain"(), result)
println()

metrics = traffic_metrics(model)
println("Ieradušies: ", metrics.generated, " | izbraukuši: ", metrics.departed,
        " | uz ceļa: ", metrics.on_road, " | pie ieejas: ", metrics.pending)
println("Vidējā līdz šim uzkrātā aizkave: ", round(metrics.mean_delay_per_arrival_s; digits = 2), " s")
println("Maksimālā rinda pa virzieniem: ", metrics.by_direction.peak_queue)
