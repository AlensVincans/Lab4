# DE1108 krustojuma satiksmes simulācija

Julia pakotne modelē vienu četru pieeju krustojumu un darbojas ar RTU TwinSim.jl CPU izpildvidi. [Referāta sadaļa latviešu valodā](docs/krustojuma-modelis.md).

## Palaišana

Pārbaudīts ar Julia 1.13 (rezultāti iegūti ar 1.13.3 un 1.13.4, skat. `results/*environment*.txt`). Komandas izpilda repozitorija saknes mapē.

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. examples/cpu.jl
julia --project=. -e 'using Pkg; Pkg.test()'
```

TwinSim 0.2.0 avota revīzija ir fiksēta failā `Project.toml`, un atkarību versijas ir saglabātas failā `Manifest.toml`.

## Modeļa izmantošana

```julia
using TrafficIntersection, TwinSim

m = Intersection(lane_cells = 20, dt = 1.0, green_ns = 30, green_ew = 25,
                 clearance = 2, rates = (540, 480, 360, 360), seed = 42)
check_model_interface(m)
run!(m; backend = CPUBackend(), steps = 600)
traffic_metrics(m)
```

- Parametru un rezultātu secība ir ziemeļi, dienvidi, austrumi un rietumi.
- `dt` ir sekundes vienā solī. `green_ns`, `green_ew` un `clearance` ir soļu skaits. `clearance` piemēro pēc katras zaļās fāzes, un 0 šo starpfāzi izlaiž.
- `rates` ir transportlīdzekļi stundā katrā pieejā. Katrā solī tiek ģenerēts ne vairāk kā viens auto pieejā ar varbūtību `rate × dt / 3600`. Lai padotu determinētus vai mainīgus ievaddatus, norādi `arrivals = t -> (n, s, e, w)`, kur vērtības ir nenegatīvi veseli auto skaiti un `t` ir TwinSim laiks sekundēs soļa sākumā.
- `state(m)` atgriež aktuālo 0/1 aizņemtības matricu. Rinda 1 ir joslas ieeja, pēdējā rinda ir stoplīnija. Pēc soļa matrica jāiegūst atkārtoti. Saglabājamam momentuzņēmumam izmanto `copy(state(m))`.
- `signal_phase(m)` parāda nākamā soļa signālu. Atkārtoti `run!` izsaukumi turpina simulāciju. Lai sāktu citu scenāriju no tukša stāvokļa, izveido jaunu modeli.
- `traffic_metrics(m)` atgriež ierašanās, izbraukšanas, aizņemtības, rindas un aizkaves rādītājus. `pending` ir auto pirms joslas ieejas. `queued` ietver pēdējā solī bloķētos auto un tos, kuri vēl ir pirms ieejas. Vidējā aizkave ir līdz mērījuma brīdim uzkrātās aizkaves summa, dalīta ar visu ieradušos auto skaitu.

Modelis pieņem vienu joslu katrā pieejā, kustību tikai taisni un izbraukšanu vienā solī.

## Paralēlā scenāriju izpilde (Alens Vincāns)

```sh
julia --project=. --threads=4 -e 'using Pkg; Pkg.test()'
julia --project=. --threads=1 examples/benchmark_threads.jl
julia --project=. --threads=2 examples/benchmark_threads.jl
julia --project=. --threads=4 examples/benchmark_threads.jl
julia --project=. --threads=8 examples/benchmark_threads.jl
python -m pip install matplotlib
python examples/plot_threads.py
```

Izvēlies aparatūrai atbilstošu pavedienu skaitu. CSV, vides apraksti un grafiki tiek saglabāti `results/`. Skat. [metodiku](docs/paralela-izpilde.md). GPU atbalsts šajā papildinājumā nav realizēts.

## Scenāriju salīdzinājums un validācija (Darija Rumjanceva)

```sh
julia --project=. --threads=4 examples/scenario_analysis.jl
python examples/plot_scenarios.py
```

Skripts salīdzina četrus luksoforu režīmus (Z-D/A-R zaļais: A 30/30, B 40/20, C 20/40, D 45/30) pie četriem intensitātes līmeņiem (0,5x-2x no bāzes 540/480/360/360 auto/h), katru ar 10 seed vērtībām (1-10), 3600 soļi (1 h) katrā izpildē. Pēc tam tas veic validācijas pārbaudes: auto bilance, apkalpoto auto daļa zemā slodzē, izbraukušo skaits ciklā piesātinājumā (teorētiski ceil(zaļais/2)), aizkaves pieaugums līdz ar intensitāti un rindas pieaugums pārslodzē. Rezultātus ietekmē tikai seed vērtības, nevis pavedienu skaits.

Rezultāti `results/`: `scenarios_runs.csv`, `scenarios_summary.csv`, `scenarios_recommendation.csv`, `validation.csv`, `scenarios_environment.txt`, `scenarios_delay.png`, `scenarios_queue.png`.

## Digitālā dvīņa cikls (4. laboratorijas darbs)

```sh
julia --project=. examples/twin.jl
python examples/plot_twin.py
```

Sensora dati ir **sintētiski** (`synthetic_series`, seed 42): ziemeļu pieejas stoplīnijas detektora skaitījums ik pēc 10 minūtēm vienā diennaktī (144 novērojumi) ar trokšņiem un trim ievietotām anomālijām: `Spike` (06:30), `Stuck` (09:00-13:00) un `LevelShift` (no 18:10). Modeļa ierašanās izmanto seed 7. Dvīnis katrā logā simulē 600 soļus, salīdzina simulēto un novēroto skaitu (atlikums), pie atlikuma virs 30 ziņo trauksmi, citādi pēc novērotās intensitātes automātiski izvēlas režīmu B vai D. Salīdzinājumam tā pati diena tiek simulēta ar fiksētu režīmu A.

Rezultāti `results/twin/`: `observations.csv`, `twin_log.csv`, `twin_log_fixed_A.csv`, `metrics.csv`, `metrics_fixed_A.csv`, `threshold_sweep.csv`, `environment.txt`, `twin_detection.png`, `twin_decisions.png`.

Grafikiem vajadzīgs `matplotlib` (`python -m pip install matplotlib`). Julia skripti grafiku bibliotēkas neizmanto, tāpēc CSV var iegūt arī vidē bez tām.
