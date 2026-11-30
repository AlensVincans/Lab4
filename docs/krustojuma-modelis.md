# Krustojuma simulācijas modelis

## Sistēma un modelēšanas pieņēmumi

Modelēts viens regulējams pilsētas krustojums. No ziemeļiem, dienvidiem, austrumiem un rietumiem pienāk transportlīdzekļi, kas šķērso krustojumu taisnā virzienā. Katrā pieejā ir viena josla ar vienāda garuma šūnām, un vienā šūnā vienlaikus var atrasties viens transportlīdzeklis. Vienā laika solī transportlīdzeklis pārvietojas par vienu šūnu vai paliek uz vietas. Izbraukšanu pāri stoplīnijai uzskaita tajā pašā solī, kad to atļauj signāls. Modelī abstrahēti pagriezieni, gājēji, paātrinājumi un sastrēgumi aiz krustojuma. Atļautais pretējo virzienu pāris tādēļ var izbraukt vienlaikus.

## Transportlīdzekļu kustība un luksofori

Katra soļa sākumā modelis nosaka jaunpienācējus. Sintētiskajā režīmā pieejai ar intensitāti λ transportlīdzekļi stundā un soli Δt sekundēs ierašanās varbūtība ir λΔt/3600. Konstruktors pārbauda, ka varbūtība ir robežās no 0 līdz 1 un laika solis un fāžu ilgumi ir derīgi. Viena izsaukuma rezultāti ir atkārtojami ar tādu pašu sēklu un Julia vidi. Ievades funkcija ļauj ģenerēšanu aizstāt ar iepriekš noteiktu vai laika gaitā mainīgu ierašanās skaitu. Ja ieejas šūna soļa sākumā ir aizņemta, auto gaida ārējā rindā. Rinda tiek apkalpota ierašanās secībā, un vienādiem transportlīdzekļiem pietiek glabāt to skaitu.

Kustību nosaka pēc soļa sākuma aizņemtības. Auto var pārvietoties tikai uz iepriekš tukšu šūnu. Tādējādi viens auto nevar apsteigt citu, un rinda sāk kustību pakāpeniski. Izbraukšana iespējama no pēdējās šūnas ar attiecīgā virziena zaļo signālu. Cikls sākas ar ziemeļu–dienvidu zaļo fāzi, kam seko visu virzienu sarkanais signāls, austrumu–rietumu zaļā fāze un otrs visu virzienu sarkanais signāls. Fāzes aprēķina pēc izpildīto soļu skaita un konfigurētā cikla garuma. Zaļās fāzes var konfigurēt neatkarīgi un sarkanā starpfāze var ilgt nulli soļu.

## Realizācija un TwinSim saskarne

Pakotne realizē RTU TwinSim `AbstractModel` saskarni. `state` atgriež aktuālo joslu aizņemtības matricu, `timestep` norāda soļa ilgumu un `clock` atgriež dzinēja pārvaldītu laika atsauci. `step!(::CPUBackend, model, t)` nolasa ierašanās skaitu laikā `t` un aprēķina nākamo stāvokli otrā buferī. Pēc soļa abi buferi apmainās vietām. Aizņemtību skenē no stoplīnijas uz ieeju, izmantojot jau nolasīto kaimiņšūnas aizņemtību. Katra šūna tiek nolasīta un ierakstīta vienreiz.

`cells` noklusējums ir matricas elementu skaits. `bytes_per_cell` skaidri fiksē divus baitus uz šūnu, kas sakrīt ar TwinSim noklusējumu vienu baitu platiem elementiem. Vērtība aptver aizņemtības buferus. Faktiskais atmiņas patēriņš ietver arī ierašanās ģenerēšanu un virzienu skaitītājus. `flops_per_cell` ir 0, jo šūnu atjaunināšanā izmanto veselus skaitļus un loģiskas darbības. Noklusētā `sum_state` saskaita auto joslās, un masas bilanci pārbauda, tai pieskaitot ārējā rindā gaidošos un izbraukušos auto. Šajā komponentā izmanto CPU izpildi un laika vai soļu skaita apturēšanas kritērijus. Konverģences kritērijs periodiskai plūsmai nav piemērots. Siltuma modeļa sensoru korekcija, stāvokļa saglabāšana, kā arī GPU pārvietošana un sinhronizācija šajā realizācijā netiek izmantota.

## Metrikas un pareizības pārbaude

Rindas izmērs ir iepriekš joslā bijušo bloķēto transportlīdzekļu un pēc ielaišanas vēl ārpus joslas gaidošo transportlīdzekļu skaits. Uzkrāto aizkavi iegūst, summējot katra soļa rindas izmēru un reizinot ar Δt. Vidējā aizkave uz ierašanos ņem vērā līdz mērījuma brīdim uzkrāto gaidīšanu, ieskaitot vēl neizbraukušos transportlīdzekļus. Caurlaidspēja ir izbraukušo transportlīdzekļu skaits, dalīts ar simulēto laiku un izteikts transportlīdzekļos stundā.

Determinētajā pārbaudē pirmajā solī ierodas pieci auto, no tiem divi no ziemeļiem. Katrai joslai ir divas šūnas, zaļās fāzes ilgst divus soļus un sarkanās starpfāzes vienu soli. Austrumu un rietumu auto izbrauc ceturtajā solī, pirmie ziemeļu un dienvidu auto septītajā solī, bet otrais ziemeļu auto trīspadsmitajā solī. Pie vienas sekundes soļa paredzamā uzkrātā aizkave ir 20 auto·s, ko veido 14 ziemeļos, 4 dienvidos un pa 1 austrumos un rietumos. Katru soli pārbauda arī bilanci starp piebraukušajiem, izbraukušajiem un sistēmā atlikušajiem auto. Julia 1.12.2 vidē ar fiksēto TwinSim 0.2.0 revīziju pārbaude `check_model_interface` atgrieza `true`. Papildu testi pārbauda tukšu sistēmu, vienas šūnas joslu, atkārtojamību un nederīgus parametrus. Šīs pārbaudes verificē programmas noteikumus. Modeļa atbilstības novērtēšanai konkrētam krustojumam vajadzīgi novēroti plūsmas un rindu dati.

TwinSim saskarnes avots ir RTU pakotnes [modeļa līgums](https://github.com/rtu-lv/TwinSim.jl/blob/6be311f4298d085ddce97cf0e22d6edb813b4dfe/src/model.jl).

Šīs sadaļas sākotnējais formulējums sagatavots ar OpenAI Codex palīdzību.
