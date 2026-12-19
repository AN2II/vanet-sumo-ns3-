// =============================================================================
//  Projet 9 – VANET : communications V2V/V2I avec SUMO et NS-3
//  Rapport de projet — source Typst
//  Compilation : typst compile rapport.typ   (ou  python3 -c "import typst; typst.compile('rapport.typ', output='rapport.pdf')")
// =============================================================================

// ---------- À personnaliser ----------
#let titre = "VANET : communications V2V/V2I avec SUMO et NS-3"
#let sous-titre = "Projet 9 — Réseaux sans fil et IoT"
#let auteur = "Nom Prénom"
#let etablissement = "Établissement — Filière"
#let date = "Octobre 2026"
// -------------------------------------

#set document(title: titre, author: auteur)
#set page(paper: "a4", margin: (x: 2.2cm, y: 2.4cm),
  numbering: "1", number-align: center,
  header: context {
    if counter(page).get().first() > 1 [
      #set text(size: 9pt, fill: luma(100))
      #titre #h(1fr) Projet 9
      #line(length: 100%, stroke: 0.4pt + luma(180))
    ]
  })
#set text(lang: "fr", font: ("Liberation Sans", "DejaVu Sans"), size: 10.5pt)
#set par(justify: true, leading: 0.65em)
#set heading(numbering: "1.1")
#show heading.where(level: 1): it => { pagebreak(weak: true); v(0.4em); text(size: 16pt, it); v(0.6em) }
#show heading.where(level: 2): it => { v(0.9em); text(size: 12.5pt, it); v(0.4em) }
#show heading.where(level: 3): it => { v(0.6em); text(size: 11pt, it); v(0.3em) }
#show raw.where(block: true): it => block(fill: luma(246), inset: 8pt, radius: 4pt, width: 100%, text(size: 8.5pt, it))
#show raw.where(block: false): it => box(fill: luma(240), inset: (x: 3pt), outset: (y: 2pt), radius: 2pt, text(size: 9pt, it))
#show table: set text(size: 9pt)
#set table(stroke: (x, y) => if y == 0 { (bottom: 0.8pt + black) } else { (bottom: 0.3pt + luma(200)) },
  fill: (x, y) => if y == 0 { luma(235) })
#show figure.caption: set text(size: 9pt, fill: luma(60))
#set figure(gap: 0.6em)

// ---------- Page de titre ----------
#align(center + horizon)[
  #v(2cm)
  #text(size: 12pt, fill: luma(90))[#sous-titre]
  #v(0.8cm)
  #text(size: 24pt, weight: "bold")[#titre]
  #v(0.6cm)
  #text(size: 12pt)[Simulation couplée trafic routier + réseau 802.11p : \ étude de la fiabilité, du délai et de la couverture des échanges véhiculaires]
  #v(2.5cm)
  #line(length: 40%, stroke: 0.6pt + luma(150))
  #v(0.6cm)
  #text(size: 13pt, weight: "bold")[#auteur]
  #v(0.3cm)
  #text(size: 11pt, fill: luma(80))[#etablissement]
  #v(0.3cm)
  #text(size: 11pt, fill: luma(80))[#date]
  #v(1fr)
  #text(size: 9.5pt, fill: luma(110))[Outils : SUMO 1.28 · NS-3 3.44 · Python 3 (pandas, matplotlib) · Typst]
]
#pagebreak()

// ---------- Résumé + sommaire ----------
#heading(numbering: none, outlined: false)[Résumé]
Ce projet étudie par simulation les communications véhicule-à-véhicule (V2V) et véhicule-à-infrastructure (V2I/I2V) d'un réseau VANET urbain, en couplant le simulateur de trafic SUMO et le simulateur réseau NS-3. Un scénario Manhattan de 800 m × 800 m (20 à 120 véhicules) est généré avec SUMO et rejoué dans NS-3, où un modèle complet IEEE 802.11p (canal 178, 10 MHz, 6 Mbit/s, Two-Ray Ground + Nakagami) supporte trois applications : balises CAM en broadcast, rapports unicast vers des RSU et alertes diffusées par les RSU. Une campagne de 48 simulations mesure l'influence de la densité, de la fréquence des balises, de la puissance d'émission et du nombre de RSU sur le taux de délivrance (PDR), le délai, le débit et les pertes PHY.

Les résultats montrent que le PDR V2V dans un rayon de 250 m passe de 80 % à 64 % quand la densité quadruple et de 81 % à 58 % quand la fréquence des CAM passe de 1 à 20 Hz, les collisions par terminal caché dominant dès que la charge offerte dépasse la moitié de la capacité du canal. Le V2I unicast, protégé par les retransmissions, reste au-dessus de 93 % au prix d'un délai 5 à 10 fois supérieur. La puissance d'émission est le levier le plus efficace sur une petite zone (PDR à 250 m de 36 % à 86 % entre 10 et 30 dBm) et le déploiement de 4 RSU aux carrefours fait passer le PDR V2I de 68 % à 98 %.

*Mots-clés* : VANET, IEEE 802.11p, CAM, V2V, V2I, RSU, SUMO, NS-3, PDR, congestion du canal.

#v(1em)
#outline(title: "Sommaire", indent: 1.2em, depth: 2)

// =============================================================================
= Introduction

Les réseaux véhiculaires ad hoc (VANET) sont la brique de communication des systèmes de transport intelligents (ITS) : anticollision, alerte de freinage d'urgence, information trafic, feux coopératifs. Les véhicules échangent des messages de présence (CAM) et d'événement (DENM) sans infrastructure centrale, avec une topologie qui change en permanence à cause de la mobilité. Évaluer ces protocoles sur route réelle est coûteux et dangereux ; la simulation couplée trafic + réseau est donc la méthode de référence.

*Objectifs du projet.*
+ Construire un scénario de mobilité urbaine réaliste avec SUMO et l'exporter vers NS-3.
+ Implémenter dans NS-3 un modèle VANET complet : PHY/MAC 802.11p, propagation urbaine, applications CAM (V2V), rapport vers RSU (V2I) et alerte depuis RSU (I2V).
+ Mener une campagne d'expériences (densité, fréquence des balises, puissance, RSU) et analyser PDR, délai, débit et pertes PHY.
+ Identifier les limites du modèle et les pistes d'extension (couplage temps réel TraCI, multi-canal, sécurité).

*Périmètre.* Le couplage est hors-ligne (trace de mobilité SUMO rejouée dans NS-3), ce qui suffit pour des applications d'information sans rétroaction sur la conduite. Les échanges sont mono-saut (pas de routage multi-saut) : c'est le cas des messages de sécurité ITS, diffusés localement.

// =============================================================================
= État de l'art

== Les réseaux VANET

Un VANET (_Vehicular Ad hoc Network_) est un réseau mobile ad hoc dont les nœuds sont des véhicules (OBU, _On-Board Unit_) et des équipements fixes de bord de route (RSU, _Road Side Unit_). Ses particularités par rapport aux MANET classiques : mobilité élevée mais contrainte par la voirie, topologie très dynamique, pas de contrainte d'énergie, exigences de latence fortes pour la sécurité (≤ 100 ms) et densité très variable (route déserte vs embouteillage).

#figure(
  table(columns: (auto, auto, 1fr, auto), align: left,
    [*Mode*], [*Sens*], [*Exemple d'usage*], [*Portée typique*],
    [V2V], [Véhicule ↔ véhicule], [Freinage d'urgence, anticollision, peloton], [100 à 300 m],
    [V2I / I2V], [Véhicule ↔ RSU], [Information trafic, feux coopératifs, péage, remontée de données], [300 à 1 000 m],
    [V2X], [Véhicule ↔ tout], [Protection des usagers vulnérables, services cloud], [Variable]),
  caption: [Modes de communication dans un VANET.])

== IEEE 802.11p, WAVE et ETSI ITS-G5

La norme IEEE 802.11p (intégrée à 802.11-2012) adapte le Wi-Fi aux véhicules : bande 5,85–5,925 GHz (DSRC), canaux de 10 MHz (au lieu de 20 MHz) pour résister à l'étalement temporel, modulation OFDM de 3 à 27 Mbit/s (6 Mbit/s par défaut), et mode OCB (_Outside the Context of a BSS_) qui supprime l'association et l'authentification pour permettre un échange immédiat entre véhicules qui se croisent. Au-dessus, la pile IEEE 1609 (WAVE) aux États-Unis et ETSI ITS-G5 en Europe définissent un canal de contrôle (CCH, canal 178) pour les messages de sécurité et des canaux de service (SCH) pour les autres applications.

L'alternative cellulaire C-V2X (3GPP LTE-V2X puis 5G NR-V2X) utilise le mode PC5 (_sidelink_) avec allocation semi-persistante des ressources ; elle offre une meilleure efficacité en forte densité mais reste hors du périmètre de ce projet.

== Messages CAM et DENM

ETSI définit deux messages de base :
- *CAM* (_Cooperative Awareness Message_) : balise périodique (1 à 10 Hz) portant position, vitesse, cap et dimensions du véhicule ; diffusée en broadcast mono-saut sur le CCH. C'est le trafic de fond de tout VANET et le principal consommateur de canal.
- *DENM* (_Decentralized Environmental Notification Message_) : message événementiel (accident, chaussée glissante, véhicule arrêté), répété pendant la durée de l'événement et éventuellement relayé.

Le phénomène critique est la *congestion du canal* : avec $N$ véhicules à portée émettant $f$ CAM/s, la charge offerte croît en $N times f$ et les collisions augmentent, d'où les mécanismes de contrôle de congestion (DCC, ETSI TS 102 687) qui réduisent la fréquence ou la puissance d'émission.

== Simulation des VANET : couplage trafic + réseau

Le simulateur réseau ne modélise pas le trafic routier et le simulateur de trafic ignore le réseau : il faut les coupler.

#figure(
  table(columns: (auto, 1fr, 1fr, auto, auto), align: left,
    [*Approche*], [*Principe*], [*Outils*], [*Avantage*], [*Limite*],
    [Hors-ligne], [SUMO produit une trace de positions, rejouée dans NS-3], [traceExporter.py + Ns2MobilityHelper], [Simple, reproductible, rapide], [Le réseau ne modifie pas la conduite],
    [Temps réel], [NS-3 pilote SUMO pas à pas par TraCI], [ns3-sumo-coupling, Veins (OMNeT++), iTETRIS, Artery], [Applications réactives], [Plus complexe, plus lent]),
  caption: [Deux approches de couplage trafic–réseau.])

Ce projet utilise l'approche hors-ligne, suffisante pour mesurer les performances de la couche communication, et discute l'approche TraCI en perspective.

// =============================================================================
= Outils et environnement

#figure(
  table(columns: (auto, auto, 1fr), align: left,
    [*Outil*], [*Version*], [*Rôle dans le projet*],
    [SUMO (Eclipse)], [1.28.0], [Génération du réseau routier, des itinéraires et simulation microscopique du trafic],
    [netgenerate, randomTrips.py, traceExporter.py], [SUMO 1.28], [Grille Manhattan, trajets aléatoires, conversion FCD → format ns-2],
    [NS-3], [3.44], [Simulation réseau : PHY/MAC 802.11p, propagation, pile IP, applications, traces],
    [Modules NS-3], [—], [wifi, mobility (Ns2MobilityHelper), internet, applications, flow-monitor, propagation],
    [g++ / CMake], [GCC 13.3, C++20], [Compilation du programme de simulation],
    [Python 3 + pandas + matplotlib], [3.13], [Analyse des CSV et tracé des courbes],
    [Système], [Ubuntu 24.04, 2 vCPU, 8 Go], [Exécution de la campagne (1 à 5 min par run de 100 s)]),
  caption: [Environnement logiciel.])

*Chaîne de couplage hors-ligne.* SUMO simule le trafic avec un pas de 0,1 s et enregistre la position de chaque véhicule à 1 Hz (sortie FCD, _Floating Car Data_). `traceExporter.py` convertit cette trace au format de mobilité ns-2 (`$ns_ at t "$node_(i) setdest x y v"`), que NS-3 rejoue avec `Ns2MobilityHelper` : chaque nœud se déplace en ligne droite vers le prochain point à la vitesse donnée, ce qui reproduit fidèlement la trajectoire SUMO à l'échelle d'une seconde.

```
netgenerate ──► manhattan.net.xml ──► randomTrips.py ──► trips_N.rou.xml
                                                              │
                                       sumo -c sim_N.sumocfg ─┘──► fcd_N.xml
                                                                      │
                                                 traceExporter.py ────┘──► mobility_N.tcl
                                                                                │
                            NS-3 vanet-sim (Ns2MobilityHelper + 802.11p) ◄──────┘
                                                                                │
                                         results.csv / results_distance.csv ◄───┘──► plot_results.py
```

NS-3 a été utilisé via la distribution binaire `ns3` (PyPI) qui fournit les en-têtes et bibliothèques partagées ; le programme C++ est compilé directement contre celles-ci (`build.sh`). Il est également utilisable tel quel dans le répertoire `scratch/` d'une installation classique de ns-3 (`./ns3 run vanet-sim`).

// =============================================================================
= Scénario de mobilité SUMO

Le scénario est une grille urbaine de type Manhattan de 800 m × 800 m, générée par `netgenerate`, parcourue par 20 à 120 véhicules pendant 100 s.

#figure(
  table(columns: (auto, 1fr), align: left,
    [*Paramètre*], [*Valeur*],
    [Réseau], [Grille 5 × 5 intersections, 200 m entre intersections (25 carrefours, 80 tronçons)],
    [Voies], [2 voies par sens, vitesse limite 13,89 m/s (50 km/h)],
    [Carrefours], [21 intersections régulées par feux (`--tls.guess`), demi-tours interdits],
    [Véhicules], [N ∈ {20, 40, 80, 120}, insérés entre t = 0 et 30 s, départ en vitesse maximale],
    [Itinéraires], [`randomTrips.py` : origine/destination aléatoires, longueur minimale 1 200 m, graine 42],
    [Modèle de conduite], [Krauss (défaut SUMO), pas de simulation 0,1 s],
    [Sortie], [FCD à 1 Hz, coordonnées cartésiennes (m)],
    [Présence moyenne d'un véhicule], [84 s sur 100 s (minimum 69 s)],
    [Vitesse moyenne en mouvement], [11,3 à 11,7 m/s selon la densité]),
  caption: [Paramètres du scénario SUMO.])

*Choix de conception.* La longueur minimale des trajets (1 200 m) garantit que les véhicules restent dans la zone pendant l'essentiel de la simulation : la densité est donc stable dans la fenêtre de mesure 30–100 s. Les feux de circulation créent des files d'attente aux carrefours, c'est-à-dire des grappes localement denses de véhicules — le cas le plus défavorable pour la congestion du canal 802.11p. La graine fixe rend le trafic identique entre expériences ; seule la couche réseau change.

*Génération.* Le script `sumo/generate_scenario.sh` enchaîne les quatre étapes (réseau → trajets → simulation → export ns-2) pour chaque densité et produit `out/mobility_N.tcl`. Extrait d'une trace exportée :

```
$node_(0) set X_ 615.5
$node_(0) set Y_ -1.6
$node_(0) set Z_ 0
$ns_ at 0.0 "$node_(0) setdest 615.5 -1.6 14.72"
$ns_ at 1.0 "$node_(0) setdest 615.5 12.9 14.50"
```

Chaque ligne `setdest` donne la destination à atteindre à la seconde suivante et la vitesse de déplacement ; NS-3 interpole linéairement entre deux points.

// =============================================================================
= Modèle de simulation NS-3

Le programme `ns3/vanet-sim.cc` (≈ 600 lignes C++) instancie N véhicules mobiles et 4 RSU fixes partageant un même canal 802.11p, et mesure les performances de trois flux applicatifs : CAM (V2V), rapports vers RSU (V2I) et alertes depuis RSU (I2V).

#figure(image("figures/architecture.png", width: 92%),
  caption: [Architecture du modèle NS-3 : pile 802.11p identique sur les véhicules et les RSU, reliée par un canal radio partagé.])

Les véhicules et les RSU portent exactement la même pile radio ; seules les applications et la mobilité diffèrent. Tous partagent un canal unique (CCH), donc toute émission d'un nœud occupe le canal de ses voisins.

== Couche physique et liaison

#figure(
  table(columns: (auto, 1fr, 1fr), align: left,
    [*Élément*], [*Choix*], [*Justification*],
    [Norme], [`WIFI_STANDARD_80211p`, canal 178, 10 MHz, bande 5,9 GHz], [Canal de contrôle DSRC/ITS-G5],
    [Débit], [`OfdmRate6MbpsBW10MHz` (QPSK 1/2) pour données et contrôle], [Débit par défaut 802.11p : bon compromis portée / capacité],
    [Puissance], [10 à 30 dBm (20 dBm par défaut)], [Plage autorisée 802.11p (classes B à D)],
    [MAC], [`AdhocWifiMac` (pas d'association, équivalent OCB), CSMA/CA, sans RTS/CTS], [Les CAM sont en broadcast : pas d'acquittement, pas de retransmission],
    [Propagation], [`TwoRayGroundPropagationLossModel` (f = 5,89 GHz, antennes à 1,5 m) + `NakagamiPropagationLossModel`], [Modèle à deux rayons pour les distances > 100 m, Nakagami-m pour les évanouissements rapides urbains],
    [Délai], [`ConstantSpeedPropagationDelayModel`], [Vitesse de la lumière]),
  caption: [Configuration PHY/MAC et propagation.])

== Applications

Trois applications NS-3 ont été écrites sur sockets UDP, avec un en-tête applicatif `VanetHeader` (type, identifiant source, numéro de séquence, horodatage d'émission, position x/y de l'émetteur) qui permet de calculer le délai et la distance émetteur-récepteur à la réception.

#figure(
  table(columns: (auto, auto, 1fr, 1fr), align: left,
    [*Application*], [*Nœud*], [*Trafic*], [*Destination*],
    [`CamApp`], [Véhicule], [200 octets toutes les 1/f s (f = 1 à 20 Hz), gigue ±5 %, démarrage aléatoire], [Broadcast 255.255.255.255:9000],
    [`V2iApp`], [Véhicule], [500 octets toutes les 1 s], [Unicast vers le RSU géométriquement le plus proche, port 9001],
    [`I2vApp`], [RSU], [300 octets toutes les 1 s], [Broadcast, port 9002]),
  caption: [Applications simulées.])

Les trames unicast V2I bénéficient de l'acquittement et des retransmissions 802.11 (jusqu'à 7 tentatives), contrairement aux broadcasts : c'est ce qui explique les différences de PDR et de délai observées plus loin.

== Métriques

La fenêtre de mesure est 30–100 s (les 30 premières secondes correspondent à l'insertion des véhicules dans SUMO).

#figure(
  table(columns: (auto, 1fr), align: left,
    [*Métrique*], [*Définition*],
    [PDR V2V (R = 250 m)], [CAM reçues par des véhicules situés à ≤ 250 m de l'émetteur, divisées par le nombre de véhicules à ≤ 250 m au moment de chaque émission],
    [PDR V2V par distance], [Même rapport, par tranche de 50 m (0–50, 50–100, …, 450–500 m)],
    [Délai V2V / V2I / I2V], [Moyenne de (instant de réception − horodatage d'émission), en ms : file d'attente MAC, backoff, transmission et retransmissions],
    [PDR V2I], [Rapports reçus par les RSU / rapports envoyés],
    [Débit V2I], [Octets utiles reçus par les RSU, en kbit/s sur la fenêtre],
    [PDR I2V (R = 250 m)], [Alertes reçues par des véhicules à ≤ 250 m du RSU / véhicules à ≤ 250 m à l'émission],
    [Pertes PHY], [Trames rejetées par la couche physique, classées par cause via la trace `PhyRxDrop` : collision (réception déjà en cours, émission en cours), signal trop faible (préambule non détecté), autres]),
  caption: [Métriques mesurées.])

Formellement, pour la série de balises émises dans la fenêtre de mesure :
$ "PDR"_"V2V" = (sum_("CAM" c) |{v : d(v, c) <= R, v "reçoit" c}|) / (sum_("CAM" c) |{v : d(v, c) <= R}|) $
Le PDR est calculé géométriquement (voisins « attendus » à portée) : c'est la définition standard pour les diffusions de sécurité, où chaque véhicule proche doit avoir reçu la balise.

// =============================================================================
= Plan d'expériences

Quatre séries d'expériences font varier un paramètre à la fois autour d'une configuration de référence (80 véhicules, CAM à 10 Hz, 20 dBm, 4 RSU) ; chaque point est la moyenne de 3 runs (graines NS-3 1, 2, 3), soit 48 simulations de 100 s lancées par `ns3/run_experiments.sh`.

#figure(
  table(columns: (auto, auto, auto, auto, 1fr), align: left,
    [*Série*], [*Paramètre varié*], [*Valeurs*], [*Fixés*], [*Question posée*],
    [A – Densité], [Nombre de véhicules N], [20, 40, 80, 120], [10 Hz, 20 dBm, 4 RSU], [Comment la congestion dégrade-t-elle le V2V quand le trafic augmente ?],
    [B – Fréquence], [f CAM], [1, 2, 5, 10, 20 Hz], [N = 80, 20 dBm, 4 RSU], [Quel compromis entre fraîcheur de l'information et fiabilité ?],
    [C – Puissance], [Ptx], [10, 15, 20, 25, 30 dBm], [N = 80, 10 Hz, 4 RSU], [Augmenter la portée améliore-t-il ou dégrade-t-il la délivrance ?],
    [D – Infrastructure], [Nombre de RSU], [1 (centre), 4 (carrefours)], [N = 80, 10 Hz, 20 dBm], [Quelle couverture V2I/I2V apporte le déploiement de RSU ?]),
  caption: [Plan d'expériences.])

La trace de mobilité SUMO est identique pour une densité donnée ; la graine NS-3 ne change que les tirages radio (Nakagami, backoff, instants de départ des applications). L'écart-type entre graines est inférieur à 0,3 point pour le PDR V2V et à 4 points pour le PDR V2I.

// =============================================================================
= Résultats et analyse

La diffusion V2V se dégrade régulièrement avec la charge du canal (PDR de 80 % à 64 % de 20 à 120 véhicules, délai multiplié par 2,7) alors que le V2I unicast, protégé par les acquittements, reste au-dessus de 93 % ; la portée utile des balises est de l'ordre de 150 à 250 m selon la densité.

== Série A – influence de la densité

#figure(image("figures/density.png", width: 100%),
  caption: [Série A : PDR, délai de bout en bout et part des pertes PHY dues aux collisions en fonction du nombre de véhicules (CAM 10 Hz, 20 dBm, 4 RSU ; moyenne ± écart-type sur 3 graines).])

Le V2V et l'I2V, tous deux en broadcast, suivent exactement la même pente : sans acquittement, chaque collision ou évanouissement est une perte définitive. Le V2I unicast se maintient grâce aux retransmissions 802.11 (jusqu'à 7 tentatives), au prix d'un délai 5 à 10 fois plus élevé ; il ne fléchit (93 %) qu'à 120 véhicules, quand le compteur de retransmissions commence à être épuisé.

#figure(
  table(columns: 8, align: (left, right, right, right, right, right, right, right),
    [*N*], [*Délai V2V (ms)*], [*Délai V2I (ms)*], [*Débit V2I (kbit/s)*], [*Charge offerte (kbit/s)*], [*Trames PHY*], [*Pertes collision*], [*Pertes signal faible*],
    [20], [0,99], [10,1], [77], [621], [18 292], [15 066], [206 620],
    [40], [1,11], [6,8], [156], [1 243], [36 610], [109 617], [749 194],
    [80], [1,55], [8,8], [312], [2 543], [74 921], [885 980], [2 740 942],
    [120], [2,66], [16,4], [448], [3 889], [114 575], [3 007 926], [6 031 725]),
  caption: [Série A : délais, débit et pertes PHY (moyennes de 3 graines, fenêtre 30–100 s).])

La charge offerte au canal croît linéairement avec N (≈ 32 kbit/s par véhicule à 10 Hz) et atteint 3,9 Mbit/s à 120 véhicules, soit 65 % de la capacité brute de 6 Mbit/s : le canal entre en régime de congestion. Les pertes par collision (réception interrompue par une autre trame ou par une émission locale) sont multipliées par 200 entre N = 20 et N = 120, quand le nombre de trames n'est multiplié que par 6 : c'est la signature du problème du terminal caché, que CSMA/CA ne résout pas sans RTS/CTS, inutilisable en broadcast. Les pertes « signal faible » (préambule non détecté) sont attendues : elles comptent toutes les trames émises hors de portée, c'est-à-dire la majorité des paires de nœuds dans une zone de 800 m.

#figure(image("figures/distance.png", width: 80%),
  caption: [PDR des CAM par tranche de distance émetteur–récepteur, pour chaque densité (10 Hz, 20 dBm, 3 graines cumulées).])

Le PDR décroît avec la distance dès les premières tranches (effet Nakagami) puis chute entre 100 et 300 m. À N = 20, 73 % des balises sont reçues à 200–250 m ; à N = 120, seulement 55 %. La portée « fiable » (PDR ≥ 80 %) passe ainsi de 150 m à 100 m quand la densité quadruple : plus le trafic est dense, plus la zone de conscience coopérative de chaque véhicule se rétrécit, ce qui est précisément la situation où elle devrait être la plus large.

== Série B – influence de la fréquence des balises

#figure(image("figures/beacon.png", width: 100%),
  caption: [Série B : PDR, délai et collisions en fonction de la fréquence des CAM (N = 80, 20 dBm, 4 RSU).])

Jusqu'à 5 Hz la dégradation est douce (−4 points) ; de 10 à 20 Hz elle s'accélère (−13 points) et le délai V2V est multiplié par 5 (1,55 → 7,9 ms) : les files d'attente MAC se remplissent plus vite que le canal ne se libère. À 20 Hz, même le V2I unicast recule à 90 % et son délai atteint 23,5 ms, les retransmissions se disputant le canal avec les balises.

#figure(
  table(columns: 8, align: (left, right, right, right, right, right, right, right),
    [*f (Hz)*], [*PDR V2V (%)*], [*Délai V2V (ms)*], [*Délai V2I (ms)*], [*PDR V2I (%)*], [*Charge offerte (kbit/s)*], [*Pertes collision*], [*CAM reçues / véhicule / s*],
    [1], [80,9], [0,98], [7,4], [99,7], [759], [63 190], [15],
    [2], [79,9], [1,03], [7,1], [98,7], [951], [102 500], [29],
    [5], [76,9], [1,16], [8,7], [98,4], [1 547], [303 217], [71],
    [10], [71,0], [1,55], [8,8], [97,6], [2 543], [885 980], [130],
    [20], [58,4], [7,89], [23,5], [89,9], [4 534], [2 922 393], [215]),
  caption: [Série B : synthèse (N = 80).])

La dernière colonne montre le compromis utile : doubler la fréquence de 10 à 20 Hz n'apporte que 65 % de balises reçues en plus (215 contre 130 par seconde) pour un canal chargé à 75 % et un délai cinq fois plus long. Pour une application de sécurité, 10 Hz (le maximum ETSI) reste acceptable à 80 véhicules, mais 20 Hz n'a plus d'intérêt : c'est exactement ce que le mécanisme DCC d'ETSI formalise en ramenant la fréquence vers 2–5 Hz lorsque l'occupation du canal dépasse un seuil.

== Série C – influence de la puissance d'émission

#figure(image("figures/txpower.png", width: 100%),
  caption: [Série C : PDR, délai et collisions en fonction de la puissance d'émission (N = 80, 10 Hz, 4 RSU).])

À 10 dBm la portée est inférieure à 100 m : le PDR à 250 m tombe à 36 % et les RSU, placés aux carrefours, ne sont joignables que depuis leurs abords (V2I à 29 %). Chaque pas de 5 dBm étend la portée et améliore le PDR, avec un rendement décroissant (+21, +14, +9, +6 points). Contrairement à l'intuition, les pertes par collision n'augmentent pas avec la puissance : elles culminent à 20 dBm puis diminuent, car un signal plus fort permet à davantage de véhicules de se détecter mutuellement (détection de porteuse), ce qui réduit le nombre de terminaux cachés.

#figure(
  table(columns: 8, align: (left, right, right, right, right, right, right, right),
    [*Ptx (dBm)*], [*PDR 0–50 m*], [*PDR 100–150 m*], [*PDR 200–250 m*], [*PDR 300–350 m*], [*Pertes collision*], [*Pertes signal faible*], [*Délai V2I (ms)*],
    [10], [96,5 %], [24,3 %], [14,3 %], [0,7 %], [352 507], [4 304 861], [23,7],
    [15], [93,2 %], [51,5 %], [41,6 %], [13,4 %], [760 124], [4 184 278], [17,6],
    [20], [90,5 %], [68,6 %], [62,5 %], [39,1 %], [885 980], [2 740 942], [8,8],
    [25], [90,5 %], [78,4 %], [74,9 %], [60,5 %], [821 236], [1 563 372], [7,5],
    [30], [92,5 %], [84,8 %], [82,8 %], [74,7 %], [654 983], [818 387], [6,7]),
  caption: [Série C : PDR V2V par tranche de distance et pertes PHY selon la puissance.])

Le revers apparaît dans la première tranche : à 0–50 m, le PDR recule de 96,5 % (10 dBm) à 90,5 % (20–25 dBm). Les voisins immédiats, ceux qui comptent pour l'anticollision, perdent quelques balises parce que des émetteurs lointains occupent désormais le canal. Dans une zone de 800 m, 30 dBm couvre pratiquement toute la grille et la puissance maximale est la meilleure option ; sur un réseau plus étendu ou plus dense, cette charge supplémentaire finirait par saturer le canal, d'où les schémas de contrôle de puissance (D-FPAV, ETSI DCC) qui cherchent le rayon minimal garantissant une portée de sécurité cible.

== Série D – influence du nombre de RSU

Passer d'un RSU central à quatre RSU aux carrefours fait monter le PDR V2I de 68 % à 98 % et triple la couverture des alertes I2V, sans effet mesurable sur le V2V.

#figure(
  table(columns: 9, align: (left, right, right, right, right, right, right, right, right),
    [*Configuration*], [*PDR V2I*], [*Rapports reçus / 5 600*], [*Débit V2I (kbit/s)*], [*Délai V2I (ms)*], [*Véhicules couverts par alerte*], [*PDR I2V*], [*Délai I2V (ms)*], [*PDR V2V*],
    [1 RSU au centre], [67,9 %], [3 804], [217], [7,0], [27,8], [69,8 %], [5,4], [70,5 %],
    [4 RSU aux carrefours], [97,6 %], [5 464], [312], [8,8], [83,7], [71,1 %], [2,0], [71,0 %]),
  caption: [Série D : 1 RSU vs 4 RSU (N = 80, 10 Hz, 20 dBm).])

#figure(image("figures/rsu.png", width: 100%),
  caption: [Série D : PDR, délai et collisions pour 1 et 4 RSU.])

Avec un seul RSU, un tiers des rapports est perdu : les véhicules situés dans les coins de la grille (jusqu'à 565 m du centre) sont hors de portée fiable à 20 dBm, et les retransmissions 802.11 ne compensent pas un lien absent. Le délai I2V y est aussi 2,7 fois plus long, car l'unique RSU dessert plus de véhicules par alerte dans un voisinage radio plus chargé. Quatre RSU espacés de 400 m ramènent chaque véhicule à moins de 283 m d'un RSU, ce qui correspond à la portée fiable mesurée en série C. La règle de dimensionnement qui en découle : un RSU par maille de 400 m environ à 20 dBm, ou un RSU par maille de 800 m à 30 dBm.

== Synthèse

#figure(
  table(columns: (auto, 1fr, 1fr, 1fr), align: left,
    [*Paramètre*], [*Effet sur le V2V (broadcast)*], [*Effet sur le V2I (unicast)*], [*Levier recommandé*],
    [Densité 20 → 120], [PDR 80 → 64 %, délai ×2,7, collisions ×200], [PDR stable > 93 %, délai ×1,6], [Contrôle de congestion (DCC) dès 80 véhicules],
    [Fréquence CAM 1 → 20 Hz], [PDR 81 → 58 %, délai ×8 au-delà de 10 Hz], [PDR 99,7 → 90 %], [Plafonner à 10 Hz ; 2–5 Hz suffisent en trafic dense],
    [Puissance 10 → 30 dBm], [PDR à 250 m 36 → 86 % ; léger recul à courte distance], [PDR 29 → 99 %], [Puissance élevée si la zone est petite ; contrôle de puissance sinon],
    [RSU 1 → 4], [Aucun], [PDR 68 → 98 %, couverture I2V ×3], [Un RSU tous les 400 m à 20 dBm]),
  caption: [Synthèse des quatre séries.])

Deux résultats structurent l'ensemble. D'abord, le broadcast sans acquittement est le maillon faible : toute perte est définitive, et la charge offerte ($N times f times$ taille) gouverne directement le PDR. Ensuite, la portée fiable des CAM en milieu urbain simulé est de 100 à 250 m selon la densité et la puissance, bien en deçà des 300 m souvent cités pour 802.11p en champ libre : c'est ce paramètre, et non le débit, qu'il faut dimensionner pour une application de sécurité.

// =============================================================================
= Discussion et perspectives

== Limites du modèle

#figure(
  table(columns: (auto, 1fr, 1fr), align: left,
    [*Limite*], [*Conséquence*], [*Comment la lever*],
    [Couplage hors-ligne], [Les messages reçus ne modifient pas la conduite : impossible de simuler un reroutage ou un freinage coopératif], [Couplage TraCI pas à pas (ns3-sumo-coupling, ou Veins sous OMNeT++)],
    [Propagation sans obstacles], [Two-Ray Ground + Nakagami ignore les bâtiments qui masquent les carrefours ; le PDR réel aux intersections serait plus faible], [`BuildingsPropagationLossModel` + module `buildings` de NS-3, ou modèle d'obstacles type Veins],
    [Canal unique (CCH)], [Tout le trafic partage 10 MHz ; en pratique les services non critiques basculent sur un SCH], [Alternance CCH/SCH (IEEE 1609.4) ou deuxième interface radio],
    [Pas de contrôle de congestion], [À forte densité le canal sature ; ETSI DCC réduirait la fréquence ou la puissance des CAM], [Boucle DCC réactive (état du canal → intervalle CAM)],
    [Mono-saut], [Les véhicules hors de portée d'un RSU ne remontent rien], [Routage géographique (GPSR) ou relais multi-saut des DENM],
    [Trace FCD à 1 Hz], [Interpolation linéaire entre deux positions : les virages sont lissés], [Export à 0,1 s (plus lourd)],
    [Zone 800 m × 800 m], [Effets de bord : les véhicules proches de la frontière ont moins de voisins], [Zone plus grande, ou mesures limitées au centre]),
  caption: [Limites du modèle et pistes pour les lever.])

== Pistes d'extension

+ *Sécurité des échanges.* Les CAM ne sont ni authentifiées ni chiffrées dans ce modèle. La norme IEEE 1609.2 / ETSI TS 103 097 prévoit une signature ECDSA de chaque message et des certificats pseudonymes renouvelés pour préserver la vie privée. Mesurer le surcoût (≈ 100 octets de signature + certificat, temps de vérification) sur le PDR et le délai serait une suite directe de ce travail.
+ *Attaques et détection.* Injection de fausses positions (Sybil, _ghost vehicle_), brouillage du CCH, rejeu de DENM : le simulateur permet d'évaluer des détecteurs de plausibilité (vitesse maximale, cohérence des positions successives).
+ *Comparaison avec C-V2X.* NS-3 dispose de modules LTE/5G (LENA, 5G-LENA avec _sidelink_) : comparer 802.11p et LTE-V2X mode 4 à densité égale.
+ *Applications ITS complètes.* Avec TraCI, implémenter un feu coopératif (GLOSA) ou une alerte de freinage d'urgence et mesurer l'effet sur le trafic (temps de parcours, émissions) et non plus seulement sur le réseau.

// =============================================================================
= Conclusion

Ce projet a construit une chaîne complète de simulation VANET — SUMO pour la mobilité, NS-3 pour les communications 802.11p — et l'a exploitée sur 48 simulations pour quantifier le comportement des échanges V2V, V2I et I2V dans une grille urbaine de 800 m × 800 m.

Les résultats confirment les propriétés connues des VANET avec des chiffres précis : le taux de délivrance des balises CAM décroît de 80 % à 64 % quand la densité passe de 20 à 120 véhicules, de 81 % à 58 % quand leur fréquence passe de 1 à 20 Hz, et les collisions par terminal caché dominent dès que la charge offerte dépasse la moitié de la capacité du canal. La puissance d'émission reste le levier le plus efficace sur une petite zone (PDR à 250 m de 36 % à 86 % entre 10 et 30 dBm), et le déploiement de RSU aux carrefours est indispensable au V2I (68 % → 98 %). Le V2I unicast, grâce aux retransmissions, se révèle beaucoup plus robuste que les diffusions, au prix d'un délai 5 à 10 fois supérieur.

Sur le plan méthodologique, le couplage hors-ligne par trace FCD s'est révélé simple, reproductible et suffisant pour caractériser la couche communication ; ses limites (pas de rétroaction sur la conduite, pas d'obstacles) tracent les suites naturelles du travail : couplage TraCI bidirectionnel, modèle de propagation avec bâtiments, contrôle de congestion DCC et sécurisation des messages (IEEE 1609.2). L'ensemble du code, des scénarios et des résultats est fourni avec un script de reproduction complet.

// =============================================================================
#heading(numbering: none)[Références]

+ IEEE Std 802.11-2012, clause 10.1.4 et annexe E : fonctionnement OCB (ex-802.11p) et canaux de 10 MHz.
+ ETSI EN 302 637-2 (CAM) et EN 302 637-3 (DENM) : messages de base ITS.
+ ETSI TS 102 687 : _Decentralized Congestion Control_ (DCC).
+ IEEE 1609.2 / ETSI TS 103 097 : sécurité des messages V2X.
+ Documentation NS-3 : modules `wifi` (standard 802.11p), `mobility` (`Ns2MobilityHelper`), `propagation` — #link("https://www.nsnam.org/documentation/").
+ Documentation SUMO : `netgenerate`, `randomTrips.py`, `traceExporter.py` — #link("https://sumo.dlr.de/docs/").
+ C. Sommer, R. German, F. Dressler, « Bidirectionally Coupled Network and Road Traffic Simulation for Improved IVC Analysis », _IEEE Transactions on Mobile Computing_, 2011 (Veins).
+ M. Torrent-Moreno et al., « Vehicle-to-Vehicle Communication: Fair Transmit Power Control for Safety-Critical Information », _IEEE Transactions on Vehicular Technology_, 2009.
+ T. S. Rappaport, _Wireless Communications: Principles and Practice_, 2#super[e] éd. (modèle Two-Ray Ground, distribution de Nakagami).

// =============================================================================
#heading(numbering: none)[Annexe A – Structure du projet et reproduction]

```
vanet/
├── README.md                    # prérequis, reproduction, options
├── sumo/
│   ├── generate_scenario.sh     # réseau + trajets + simulation + export ns-2
│   └── out/                     # manhattan.net.xml, trips_N.rou.xml, mobility_N.tcl
├── ns3/
│   ├── vanet-sim.cc             # programme de simulation NS-3 (C++)
│   ├── build.sh                 # compilation contre les bibliothèques ns-3
│   ├── run_experiments.sh       # campagne A–D, parallèle, reprise possible
│   └── results/                 # results.csv, results_distance.csv, runs/
├── analysis/
│   ├── plot_results.py          # agrégation moyenne ± σ + figures
│   ├── figures/                 # density.png, beacon.png, txpower.png, rsu.png, distance.png
│   └── summary.csv, summary.md, summary_distance.csv
└── rapport/
    ├── rapport.typ              # ce rapport (source Typst)
    └── figures/
```

Reproduction complète (≈ 1 h sur 2 cœurs) :

```bash
pip install eclipse-sumo ns3 pandas matplotlib typst
cd sumo && ./generate_scenario.sh 100 && cd ..
cd ns3 && ./build.sh && ./run_experiments.sh
cd ../analysis && python3 plot_results.py
cd ../rapport && typst compile rapport.typ
```

Un run isolé : `./vanet-sim --trace=../sumo/out/mobility_40.tcl --nVehicles=40 --beaconHz=10 --txPower=20 --out=results/test.csv`. Avec une installation ns-3 classique, copier `vanet-sim.cc` dans `scratch/` et lancer `./ns3 run "vanet-sim --trace=... --nVehicles=40"`.

#heading(numbering: none)[Annexe B – Options du programme `vanet-sim`]

#table(columns: (auto, auto, 1fr), align: left,
  [*Option*], [*Défaut*], [*Rôle*],
  [`--trace`], [mobility_40.tcl], [Trace de mobilité ns-2 (SUMO/traceExporter)],
  [`--nVehicles`], [40], [Nombre de véhicules (= nœuds de la trace)],
  [`--simTime`], [100], [Durée (s)],
  [`--beaconHz`], [10], [Fréquence des CAM (Hz)],
  [`--txPower`], [20], [Puissance d'émission (dBm)],
  [`--nRsu`], [4], [1 RSU au centre ou 4 aux carrefours],
  [`--v2iInterval`, `--i2vInterval`], [1], [Période des rapports V2I et alertes I2V (s)],
  [`--range`], [250], [Rayon R (m) pour le calcul du PDR géométrique],
  [`--statsStart`], [30], [Début de la fenêtre de mesure (s)],
  [`--dataRate`], [OfdmRate6MbpsBW10MHz], [Mode PHY 802.11p],
  [`--nakagami`], [true], [Évanouissement Nakagami-m],
  [`--out`, `--label`, `--seed`], [—], [Sortie CSV, étiquette de série, graine])
