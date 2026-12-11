# Krustojuma digitālais dvīnis (4. laboratorijas darba 2.-7. uzdevums).
#
#   julia --project=. examples/twin.jl
#
# Sensors ir cilpas detektors pie ziemeļu pieejas stoplīnijas. Tas ik pēc 10 minūtēm
# paziņo, cik auto šķērsojuši stoplīniju. Sensora dati ir sintētiski (synthetic_series):
# diennakts cikls, troksnis un trīs ievietotas anomālijas zināmos indeksos.
#
# Katrā 10 minūšu logā dvīnis:
#   1. sinhronizē: ievade ir tipiskās dienas pieprasījuma profils (SampledSeries);
#      modeļa stāvoklis pēc tā paša sensora netiek koriģēts (skat. komentāru pie TwinLoop);
#   2. simulē logu ar pašreizējo luksofora režīmu;
#   3. pārbauda: atlikums = novērotais skaits - simulētais skaits;
#   4. lemj: ja atlikums pārsniedz slieksni, ziņo operatoram un režīmu nemaina;
#      citādi pēc novērotās intensitātes automātiski izvēlas režīmu B vai D
#      (pamatojums: results/scenarios_recommendation.csv).
#
# Rezultāti tiek saglabāti mapē results/twin/.

using TrafficIntersection
using TwinSim
using Random
using Printf

const OUT = isempty(ARGS) ? joinpath("results", "twin") : ARGS[1]
mkpath(OUT)

const DT = 1.0                     # s vienā solī
const WINDOW_STEPS = 600           # 10 min starp novērojumiem
const WINDOW_S = WINDOW_STEPS * DT
const SAMPLES = 144                # viena diennakts
const LANE_CELLS = 20
const CLEARANCE = 2
const SEED_DATA = 42               # sintētiskie novērojumi
const SEED_MODEL = 7               # modeļa ierašanās

# Pieprasījuma sadalījums pa pieejām (N, S, A, R) attiecībā pret ziemeļiem, kā bāzes scenārijā
const SHARE = (1.0, 480 / 540, 360 / 540, 360 / 540)

# Luksoforu režīmi (Z-D zaļais, A-R zaļais), soļos
const MODES = Dict(:A => (30, 30), :B => (40, 20), :D => (45, 30))

# Režīma pārslēgšana pēc ziemeļu pieejas intensitātes, auto/h. Scenāriju analīzē B ir
# labākais līdz 1,0x (540 auto/h), D no 1,5x (810 auto/h). Divi sliekšņi (histerēze), lai
# režīms nelēkātu turp un atpakaļ trokšņa dēļ.
const SWITCH_UP = 700.0
const SWITCH_DOWN = 620.0

const THRESHOLD = 30.0                    # izvēlētais atlikuma slieksnis, auto 10 minūtēs
const THRESHOLDS = [10.0, 20.0, 30.0, 45.0]

# Anomālijas (indekss = novērojuma numurs, 1 = 00:00-00:10)
const ANOMALIES = [
    Spike(40, 60.0),        # 06:30 - pēkšņs pieplūdums vienā logā (pasākums, novirzīta plūsma)
    Stuck(55, 24),          # 09:00-13:00 - detektors iestrēgst uz vienas vērtības
    LevelShift(110, -45.0), # no 18:10 - caurlaide krītas (avārija joslā vai detektora kalibrācija)
]
const ANOMALY_RANGES = [("Spike", 40, 40), ("Stuck", 55, 78), ("LevelShift", 110, SAMPLES)]

# ---------------------------------------------------------------------------
# 3. uzdevums: sintētiskie novērojumi
# ---------------------------------------------------------------------------
# Auto skaits 10 minūtēs: vidēji 90 (540 auto/h), svārstības ±50, maksimums ap 17:00
# (140 jeb 840 auto/h), minimums ap 05:00 (40 jeb 240 auto/h), troksnis sd 8.
observed = synthetic_series(samples = SAMPLES, step = WINDOW_S,
                            baseline = 90.0, amplitude = 50.0,
                            period = 86400.0, phase = 39600.0, noise = 8.0,
                            anomalies = ANOMALIES, seed = SEED_DATA)

# Tipiskās dienas profils (bez trokšņa un anomālijām) - dvīņa pieprasījuma prognoze.
# Starp 10 minūšu punktiem vērtības interpolē lineāri.
profile = SampledSeries(observed.times, observed.clean)

# ---------------------------------------------------------------------------
# Dvīņa uzbūve
# ---------------------------------------------------------------------------
mutable struct TwinState
    mode::Symbol            # pašreizējais luksofora režīms
    last_departed::Int      # izbraukušo skaits ziemeļos iepriekšējā loga beigās
    last_residual::Float64
    last_simulated::Int
end

function set_mode!(m, st, mode)
    g_ns, g_ew = MODES[mode]
    m.green_ns = g_ns
    m.green_ew = g_ew
    m.cycle = g_ns + g_ew + 2 * m.clearance
    st.mode = mode
    return m
end

function build_twin(initial_mode)
    st = TwinState(initial_mode, 0, 0.0, 0)
    rng = Xoshiro(SEED_MODEL)
    # 1. sinhronizē (ievade): katrā solī katrā pieejā ne vairāk kā viens auto ar
    # varbūtību, kas atbilst tipiskās dienas profilam šajā laikā.
    arrivals = t -> begin
        per_step = profile(t) / WINDOW_S * DT
        ntuple(d -> Int(rand(rng) < min(1.0, per_step * SHARE[d])), 4)
    end
    g_ns, g_ew = MODES[initial_mode]
    m = Intersection(lane_cells = LANE_CELLS, dt = DT, clearance = CLEARANCE,
                     green_ns = g_ns, green_ew = g_ew, arrivals = arrivals)
    return m, st
end

function build_loop(st; automatic::Bool)
    return TwinLoop(
        # 3. pārbauda: cik auto modelis izlaida šajā logā, salīdzinot ar detektoru
        validate = (m, obs, t) -> begin
            departed = traffic_metrics(m).by_direction.departed.north
            simulated = departed - st.last_departed
            st.last_departed = departed
            st.last_simulated = simulated
            st.last_residual = obs - simulated
            (; simulated, residual = st.last_residual, mode = String(st.mode))
        end,
        # Asimilācija netiek izmantota: ja modeli pieskaņotu tam pašam detektoram, pēc
        # kura meklē anomālijas, dvīnis "pieradītu" pie bojāta sensora. Izmēģinājumā ar
        # pieprasījuma koeficienta korekciju (pastiprinājums 0,3) iestrēgušais detektors
        # nobīdīja koeficientu, un pēc tam atlikums palika virs sliekšņa visu dienu.
        assimilate = (m, obs, t) -> nothing,
        # 4. lemj
        decide = (m, checks, t) -> begin
            if checks.residual < -THRESHOLD
                return :trauksme_mazak_auto    # mazāk auto nekā gaidīts: avārija, slēgta josla vai detektors
            elseif checks.residual > THRESHOLD
                return :trauksme_vairak_auto   # vairāk auto nekā gaidīts: pieplūdums vai detektors
            end
            automatic || return Symbol("saglabat_", st.mode)
            demand = (checks.simulated + checks.residual) * 3600 / WINDOW_S   # auto/h
            new_mode = st.mode === :B && demand >= SWITCH_UP ? :D :
                       st.mode === :D && demand <= SWITCH_DOWN ? :B : st.mode
            if new_mode !== st.mode
                set_mode!(m, st, new_mode)
                return Symbol("parslegt_uz_", new_mode)
            end
            return Symbol("saglabat_", st.mode)
        end,
        steps_per_window = WINDOW_STEPS,
        check = :forecast,
    )
end

# ---------------------------------------------------------------------------
# 4. uzdevums: in-situ metrika - katra loga beigās saglabā dažus skaitļus, ne matricu
# ---------------------------------------------------------------------------
new_recorder() = MetricRecorder(
    # sava redukcija pār stāvokli: aizņemtās šūnas pēdējās 5 šūnās pirms stoplīnijas
    pie_stoplinijas = m -> begin
        s = state(m)
        n = size(s, 1)
        count(!iszero, view(s, max(1, n - 4):n, :))
    end,
    rinda = m -> traffic_metrics(m).queued,
    aizkave_kopa_s = m -> traffic_metrics(m).delay_s,
    zalais_zd = m -> m.green_ns,
)

function run_twin(initial_mode; automatic::Bool)
    model, st = build_twin(initial_mode)
    loop = build_loop(st; automatic)
    recorder = new_recorder()
    # Novērojuma laiks ir loga beigas: skaits par intervālu [t - 10 min, t).
    log = twin_run!(loop, model, observed;
                    times = observed.times .+ WINDOW_S,
                    callback = (m, info) -> recorder(m, (step = info.step,
                                                         simulated_time = simulated_time(m))))
    return log, recorder, model
end

log, recorder, model = run_twin(:B; automatic = true)
log_fixed, recorder_fixed, model_fixed = run_twin(:A; automatic = false)

show(stdout, MIME"text/plain"(), log)
println("\n")

# ---------------------------------------------------------------------------
# 5. uzdevums: atlikumi un sliekšņa izvēle
# ---------------------------------------------------------------------------
residuals = [c.residual for c in log.checks]
truth = observed.anomalous
normal = residuals[.!truth]
sigma = sqrt(sum(abs2, normal .- sum(normal) / length(normal)) / (length(normal) - 1))
@printf("Atlikumu standartnovirze normālos logos: %.1f auto / 10 min\n\n", sigma)

function anomaly_delay(flags, from, to)
    hit = findfirst(view(flags, from:to))
    return hit === nothing ? "nekad" : string(hit - 1)
end

reports = threshold_sweep(residuals, truth, THRESHOLDS)
open(joinpath(OUT, "threshold_sweep.csv"), "w") do io
    println(io, "threshold,sigmas,false_positives,false_positive_rate,precision,recall,",
                "delay_spike,delay_stuck,delay_levelshift")
    @printf("%9s %7s %6s %7s %7s %7s %8s %8s %11s\n", "slieksnis", "sigmas", "VP", "VP daļa",
            "precīz.", "pārkl.", "Spike", "Stuck", "LevelShift")
    for (thr, r) in zip(THRESHOLDS, reports)
        flags = flag_exceedances(residuals, thr)
        delays = [anomaly_delay(flags, a[2], a[3]) for a in ANOMALY_RANGES]
        println(io, join((thr, round(thr / sigma; digits = 2), r.false_positives,
                          round(r.false_positive_rate; digits = 3), round(r.precision; digits = 3),
                          round(r.recall; digits = 3), delays...), ','))
        @printf("%9.0f %7.1f %6d %7.3f %7.2f %7.2f %8s %8s %11s\n", thr, thr / sigma,
                r.false_positives, r.false_positive_rate, r.precision, r.recall, delays...)
    end
end
println("(kavējums - logu skaits no anomālijas sākuma līdz pirmajai trauksmei, 1 logs = 10 min)\n")

# ---------------------------------------------------------------------------
# 6. uzdevums: lēmumi un to ietekme
# ---------------------------------------------------------------------------
counts = Dict{Symbol,Int}()
foreach(d -> counts[d] = get(counts, d, 0) + 1, log.decisions)
println("Lēmumi (automātiskais režīms):")
for (d, n) in sort(collect(counts); by = last, rev = true)
    @printf("  %-24s %d\n", d, n)
end

clock_str(t) = @sprintf("%02d:%02d", floor(Int, t / 3600) % 24, floor(Int, t % 3600 / 60))
println("\nRežīma maiņas un trauksmes:")
for k in eachindex(log.decisions)
    d = String(log.decisions[k])
    startswith(d, "saglabat") && continue
    @printf("  %s  %-24s novērots %5.0f, simulēts %4d, atlikums %+6.1f\n",
            clock_str(log.times[k]), d, log.observations[k], log.checks[k].simulated,
            log.checks[k].residual)
end

ma = traffic_metrics(model)
mf = traffic_metrics(model_fixed)
println("\nDiennakts kopsavilkums (modelī):")
@printf("  automātiski B/D:     vidējā aizkave %.1f s, maksimālā rinda %d auto\n",
        ma.mean_delay_per_arrival_s, maximum(ma.by_direction.peak_queue))
@printf("  fiksēts režīms A:    vidējā aizkave %.1f s, maksimālā rinda %d auto\n",
        mf.mean_delay_per_arrival_s, maximum(mf.by_direction.peak_queue))
@printf("  dvīnis darbojas %.0f reizes ātrāk par reālo laiku\n", realtime_ratio(log))

# ---------------------------------------------------------------------------
# 7. uzdevums: atkārtojamības komplekts
# ---------------------------------------------------------------------------
write_csv(joinpath(OUT, "observations.csv"), observed)
write_csv(joinpath(OUT, "twin_log.csv"), log)
write_csv(joinpath(OUT, "twin_log_fixed_A.csv"), log_fixed)
write_csv(joinpath(OUT, "metrics.csv"), recorder)
write_csv(joinpath(OUT, "metrics_fixed_A.csv"), recorder_fixed)
open(joinpath(OUT, "environment.txt"), "w") do io
    println(io, "Julia: ", VERSION, "\nCPU: ", Sys.CPU_NAME, "\nSeeds: data ", SEED_DATA,
            ", model ", SEED_MODEL, "\nThreshold: ", THRESHOLD, "\nData: synthetic (synthetic_series)")
end
println("\nRezultāti saglabāti mapē ", OUT)
