# Satiksmes scenāriju salīdzinājums un modeļa validācija (2. dalībnieka daļa).
#
#   julia --project=. --threads=4 examples/scenario_analysis.jl
#
# Rezultāti tiek saglabāti mapē results/:
#   scenarios_runs.csv            katra izpilde atsevišķi
#   scenarios_summary.csv         vidējās vērtības un standartnovirze pa režīmu un intensitāti
#   scenarios_recommendation.csv  režīms ar mazāko vidējo aizkavi katrai intensitātei
#   validation.csv                validācijas pārbaužu rezultāti
#   scenarios_environment.txt     izpildes vide

using TrafficIntersection
using TwinSim
using Printf

const OUT = isempty(ARGS) ? "results" : ARGS[1]
mkpath(OUT)

const LANE_CELLS = 20
const DT = 1.0
const CLEARANCE = 2
const STEPS = 3600                                  # 1 stunda pie dt = 1 s
const SEEDS = 1:10
const BASE_RATES = (540.0, 480.0, 360.0, 360.0)     # N, S, A, R, auto/h
const DEMANDS = (0.5, 1.0, 1.5, 2.0)                # reizinātājs pret bāzes intensitāti
const MODES = (
    (name = "A", green_ns = 30, green_ew = 30),
    (name = "B", green_ns = 40, green_ew = 20),
    (name = "C", green_ns = 20, green_ew = 40),
    (name = "D", green_ns = 45, green_ew = 30),
)

cycle_steps(mode) = mode.green_ns + mode.green_ew + 2 * CLEARANCE

# Teorētiskā kapacitāte vienai joslai, auto/h. Auto var iebraukt tikai šūnā,
# kas soļa sākumā bija brīva, tāpēc no rindas izbrauc viens auto ik pēc diviem
# soļiem un zaļajā fāzē ar G soļiem izbrauc ceil(G/2) auto.
capacity(green, mode) = cld(green, 2) * 3600 / (cycle_steps(mode) * DT)

mean(x) = sum(x) / length(x)
sd(x) = length(x) < 2 ? 0.0 : sqrt(sum(abs2, x .- mean(x)) / (length(x) - 1))
r3(x) = round(x; digits = 3)

# ---------------------------------------------------------------------------
# 1. Scenāriju režģis: režīms x intensitāte x seed
# ---------------------------------------------------------------------------
cases = [(mode = mode, demand = demand, seed = seed)
         for mode in MODES for demand in DEMANDS for seed in SEEDS]
configs = [(lane_cells = LANE_CELLS, dt = DT, clearance = CLEARANCE,
            green_ns = c.mode.green_ns, green_ew = c.mode.green_ew,
            rates = BASE_RATES .* c.demand, seed = c.seed) for c in cases]

parallel = Threads.nthreads() > 1
elapsed = @elapsed results = run_scenarios(configs; steps = STEPS, parallel = parallel)
@printf("Izpildīti %d scenāriji (%d soļi katrā), %d pavedieni, %.2f s\n",
        length(configs), STEPS, Threads.nthreads(), elapsed)

open(joinpath(OUT, "scenarios_runs.csv"), "w") do io
    println(io, "mode,green_ns,green_ew,demand,seed,generated,departed,throughput_veh_h,",
                "mean_delay_s,peak_queue_max,queued_end,pending_end")
    for (c, r) in zip(cases, results)
        println(io, join((c.mode.name, c.mode.green_ns, c.mode.green_ew, c.demand, c.seed,
                          r.generated, r.departed, r3(r.throughput_veh_per_hour),
                          r3(r.mean_delay_per_arrival_s), maximum(r.by_direction.peak_queue),
                          r.queued, r.pending), ','))
    end
end

# Apkopojums pa režīmu un intensitāti
stats = NamedTuple[]
for mode in MODES, demand in DEMANDS
    idx = [i for i in eachindex(cases) if cases[i].mode == mode && cases[i].demand == demand]
    rs = results[idx]
    delay = [r.mean_delay_per_arrival_s for r in rs]
    thr = [r.throughput_veh_per_hour for r in rs]
    peak = [Float64(maximum(r.by_direction.peak_queue)) for r in rs]
    served = [r.generated == 0 ? 1.0 : r.departed / r.generated for r in rs]
    cap_ns = capacity(mode.green_ns, mode)
    cap_ew = capacity(mode.green_ew, mode)
    push!(stats, (mode = mode.name, green_ns = mode.green_ns, green_ew = mode.green_ew,
                    demand = demand, runs = length(rs),
                    delay_mean = mean(delay), delay_sd = sd(delay),
                    throughput_mean = mean(thr), peak_queue_mean = mean(peak),
                    served_share = mean(served),
                    cap_ns = cap_ns, cap_ew = cap_ew,
                    # noslodzes pakāpe x = pieprasījums / kapacitāte noslogotākajā joslā
                    x_ns = BASE_RATES[1] * demand / cap_ns,
                    x_ew = BASE_RATES[3] * demand / cap_ew))
end

open(joinpath(OUT, "scenarios_summary.csv"), "w") do io
    println(io, "mode,green_ns,green_ew,demand,runs,delay_mean_s,delay_sd_s,throughput_mean_veh_h,",
                "peak_queue_mean,served_share,cap_ns_veh_h,cap_ew_veh_h,x_ns,x_ew")
    for s in stats
        println(io, join((s.mode, s.green_ns, s.green_ew, s.demand, s.runs, r3(s.delay_mean),
                          r3(s.delay_sd), r3(s.throughput_mean), r3(s.peak_queue_mean),
                          r3(s.served_share), r3(s.cap_ns), r3(s.cap_ew), r3(s.x_ns),
                          r3(s.x_ew)), ','))
    end
end

println("\nVidējā aizkave uz vienu ieradušos auto, s (vidējais ± sd, $(length(SEEDS)) seed vērtības):")
@printf("%-14s", "režīms")
foreach(d -> @printf("%16s", "$(d)x"), DEMANDS)
println()
for mode in MODES
    @printf("%-14s", "$(mode.name) $(mode.green_ns)/$(mode.green_ew)")
    for demand in DEMANDS
        s = only(filter(s -> s.mode == mode.name && s.demand == demand, stats))
        @printf("%16s", @sprintf("%.1f ± %.1f", s.delay_mean, s.delay_sd))
    end
    println()
end

# Ieteikums: režīms ar mazāko vidējo aizkavi katrai intensitātei
open(joinpath(OUT, "scenarios_recommendation.csv"), "w") do io
    println(io, "demand,best_mode,green_ns,green_ew,delay_mean_s,x_ns,x_ew,oversaturated")
    println("\nIeteicamais režīms:")
    for demand in DEMANDS
        rows = filter(s -> s.demand == demand, stats)
        best = rows[argmin([s.delay_mean for s in rows])]
        over = best.x_ns > 1 || best.x_ew > 1
        println(io, join((demand, best.mode, best.green_ns, best.green_ew, r3(best.delay_mean),
                          r3(best.x_ns), r3(best.x_ew), over), ','))
        @printf("  %.1fx: %s (%d/%d), aizkave %.1f s%s\n", demand, best.mode, best.green_ns,
                best.green_ew, best.delay_mean, over ? ", pārslogots" : "")
    end
end

# ---------------------------------------------------------------------------
# 2. Validācija: vai modelis uzvedas, kā sagaidāms
# ---------------------------------------------------------------------------
checks = NamedTuple[]
check!(name, mode, expected, measured, ok) =
    push!(checks, (; name, mode, expected = r3(Float64(expected)),
                   measured = r3(Float64(measured)), ok))

# V1. Auto bilance katrā izpildē: ieradušies = izbraukuši + uz ceļa + pirms ieejas
balance_ok = all(r -> r.generated == r.departed + r.on_road + r.pending, results)
check!("V1 auto bilance visās izpildēs", "visi", length(results),
       count(r -> r.generated == r.departed + r.on_road + r.pending, results), balance_ok)

# V2. Zemā slodzē (0,5x) gandrīz visi auto tiek apkalpoti, un rinda pirms ieejas neveidojas
for s in filter(s -> s.demand == 0.5, stats)
    check!("V2 apkalpoto daļa pie 0,5x", s.mode, 0.95, s.served_share, s.served_share >= 0.95)
end

# V3. Piesātinātā joslā izbraukušo skaits ciklā sakrīt ar teorētisko ceil(G/2).
#     Ierašanās ir determinēta (katrā solī pa vienam auto), tāpēc rinda nekad neiztukšojas.
for mode in MODES
    cyc = cycle_steps(mode)
    m = Intersection(lane_cells = LANE_CELLS, dt = DT, clearance = CLEARANCE,
                     green_ns = mode.green_ns, green_ew = mode.green_ew,
                     arrivals = t -> (1, 1, 1, 1))
    run!(m; backend = CPUBackend(), steps = 10 * cyc)        # iesildīšana
    d0 = traffic_metrics(m).by_direction.departed
    run!(m; backend = CPUBackend(), steps = 50 * cyc)
    d1 = traffic_metrics(m).by_direction.departed
    per_cycle_ns = (d1.north - d0.north) / 50
    per_cycle_ew = (d1.east - d0.east) / 50
    check!("V3 izbraukušie ciklā Z-D piesātinājumā", mode.name, cld(mode.green_ns, 2),
           per_cycle_ns, per_cycle_ns == cld(mode.green_ns, 2))
    check!("V3 izbraukušie ciklā A-R piesātinājumā", mode.name, cld(mode.green_ew, 2),
           per_cycle_ew, per_cycle_ew == cld(mode.green_ew, 2))
end

# V4. Aizkave nesamazinās, palielinot intensitāti
for mode in MODES
    delays = [only(filter(s -> s.mode == mode.name && s.demand == d, stats)).delay_mean
              for d in DEMANDS]
    check!("V4 aizkave aug līdz ar intensitāti", mode.name, 1, Int(issorted(delays)),
           issorted(delays))
end

# V5. Pārslodzē rinda aug ar ātrumu, kas ir tuvs (pieprasījums - kapacitāte).
#     Režīms A, 2x intensitāte, ziemeļu pieeja: mēra otrajā stundā, lai izslēgtu sākuma posmu.
let mode = MODES[1], growth = Float64[], served = Float64[], arrived = Float64[]
    for seed in SEEDS
        m = Intersection(lane_cells = LANE_CELLS, dt = DT, clearance = CLEARANCE,
                         green_ns = mode.green_ns, green_ew = mode.green_ew,
                         rates = BASE_RATES .* 2.0, seed = seed)
        run!(m; backend = CPUBackend(), steps = 3600)
        a = traffic_metrics(m).by_direction
        run!(m; backend = CPUBackend(), steps = 3600)
        b = traffic_metrics(m).by_direction
        g = b.generated.north - a.generated.north
        d = b.departed.north - a.departed.north
        push!(arrived, g); push!(served, d)
        push!(growth, (b.generated.north - b.departed.north) - (a.generated.north - a.departed.north))
    end
    cap = capacity(mode.green_ns, mode) * STEPS * DT / 3600  # auto mērījuma logā (1 h)
    check!("V5 izbraukušie stundā pārslodzē = kapacitāte", mode.name, cap, mean(served),
           abs(mean(served) - cap) / cap <= 0.02)
    expected = mean(arrived) - cap
    check!("V5 rindas pieaugums stundā = pieprasījums - kapacitāte", mode.name, expected,
           mean(growth), abs(mean(growth) - expected) / expected <= 0.10)
end

open(joinpath(OUT, "validation.csv"), "w") do io
    println(io, "check,mode,expected,measured,ok")
    for c in checks
        println(io, join((c.name, c.mode, c.expected, c.measured, c.ok), ','))
    end
end

println("\nValidācija:")
for c in checks
    @printf("  %-4s %-52s %-5s gaidīts %-10s izmērīts %s\n", c.ok ? "OK" : "FAIL",
            c.name, c.mode, c.expected, c.measured)
end
@printf("\n%d no %d pārbaudēm izpildītas\n", count(c -> c.ok, checks), length(checks))

open(joinpath(OUT, "scenarios_environment.txt"), "w") do io
    println(io, "Julia: ", VERSION, "\nCPU: ", Sys.CPU_NAME, "\nLogical CPUs: ", Sys.CPU_THREADS,
            "\nJulia threads: ", Threads.nthreads(), "\nSeeds: ", SEEDS, "\nSteps: ", STEPS)
end
println("Rezultāti saglabāti mapē ", OUT)
