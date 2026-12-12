# GPU aizmugursistēma

Krustojuma modelim paredzēta pārnesama KernelAbstractions.jl realizācija. Katrs kodola darba elements aprēķina vienas joslas šūnas nākamo stāvokli, izmantojot iepriekšējā soļa masīvu. Otrs kodols apkopo rindas, aizkaves un izbraukušo transportlīdzekļu skaitu pa virzieniem. Divi buferi novērš rakstīšanas un lasīšanas konfliktus. Ienākošās plūsmas ģenerēšana paliek CPU pusē, lai saglabātu sākotnējo nejaušo skaitļu secību. TwinSim saskarnei pievienotas step!, move_to_device un sync_state! metodes.

Eksperimentā salīdzina CPUBackend() un CUDADevice() ar vienādu sākuma stāvokli, sēklu un 600 soļiem. Pirms mērījumiem pārbauda stāvokļa un satiksmes metriku sakritību, veic iesildīšanu un 11 atkārtojumus. Aprēķina mediānu, MAD un paātrinājumu T_CPU/T_GPU. Mērījuma robeža ir run! izsaukums, ieskaitot tā datu pārsūtīšanas un sinhronizācijas izmaksas. Faktiskos rezultātus pievieno pēc eksperimenta.

Ierobežojumi: četru joslu modelim ir mazs darba apjoms; katrā solī nepieciešama CPU/GPU datu apmaiņa un sinhronizācija. Otrajā kodolā ir tikai četri darba elementi. GPU var būt lēnāks nekā CPU; tas nav pamats izdomāt paātrinājumu. Turpmākais virziens ir vairāku neatkarīgu scenāriju apvienošana vienā GPU ansamblī. Lielie joslu izmēri ir sintētiska mērogošanas slodze, nevis reāla krustojuma ģeometrija.

MI izmantošana: ChatGPT izmantots GPU realizācijas un eksperimenta sagatavošanai. Kritiskā izvērtēšana: šūnu paralelizācija pati par sevi negarantē paātrinājumu, jo datu pārsūtīšana un redukcija rada virstēriņu; ieteikums jāpārbauda ar faktiskajiem mērījumiem.
