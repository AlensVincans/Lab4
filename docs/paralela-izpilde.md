# Simulācijas scenāriju paralēlā izpilde — Alens Vincāns (231RDB366)

Izmantota uzdevumu paralelizācija: darba vienība ir viens neatkarīgs krustojuma simulācijas scenārijs. Katram scenārijam izveido atsevišķu Intersection objektu ar savu stāvokli un Xoshiro ģeneratoru. Threads.@threads :dynamic sadala scenārijus starp CPU pavedieniem. Rezultāti tiek ierakstīti atšķirīgos iepriekš izdalīta masīva elementos, saglabājot sākotnējo secību. Viena scenārija laika soļi paliek secīgi. Ieguvums sagaidāms ansambļa caurlaidspējā, nevis viena scenārija latentumā.

## Mērījumu metodika

Vienādi parametri un sēklas abās realizācijās. Pirms mērījumiem pārbauda rezultātu pilnīgu sakritību. Pēc iesildīšanas veic 11 atkārtojumus, aprēķina mediānu un MAD. Mērījums ietver modeļu izveidi, simulāciju un metriku apkopošanu, bet ne CSV izvadi. Salīdzina 16, 64 un 256 scenārijus ar 20 un 100 šūnām joslā; katram 3600 soļi. Šūnu skaits maina skaitļošanas slodzi, nevis tieši automobiļu skaitu. Absolūtais paātrinājums S = Ts/Tp; efektivitāte E = S/p; caurlaidspēja N/Tp. Katram pavedienu skaitam fiksē izpildvidi. Rezultāti un secinājumi jāpapildina pēc faktiskajiem mērījumiem.

## Ierobežojumi

CPU pavedienu realizācija neaizstāj studiju darba obligāto KernelBackend un GPU salīdzinājumu. Koplietotas mutējamas ievades funkcijas nav drošas paralēlai izpildei; izmantotie scenāriji izmanto modeļa lokālo RNG. Faktiskais paātrinājums ir atkarīgs no aparatūras, plānošanas izmaksām un atmiņas slodzes.

MI izmantošana: ChatGPT izmantots paralēlās realizācijas, testu un mērījumu skripta sākotnējā varianta sagatavošanai. Kritiskai izvērtēšanai: scenāriju paralelizācija samazina kopējo ansambļa laiku, bet nepaātrina viena scenārija secīgos laika soļus; ieguvums jāpārbauda ar mērījumiem.
