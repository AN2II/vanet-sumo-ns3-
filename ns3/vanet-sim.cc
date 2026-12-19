/* -*- Mode:C++; c-file-style:"gnu"; indent-tabs-mode:nil; -*- */
/*
 * =============================================================================
 *  Projet 9 – VANET : communications V2V / V2I avec SUMO et NS-3
 * =============================================================================
 *
 *  Chaîne de simulation (couplage hors-ligne SUMO -> NS-3) :
 *
 *     SUMO (fcd-output) --> traceExporter.py --> mobility_N.tcl
 *                                                      |
 *                                                      v
 *                                   NS-3  Ns2MobilityHelper  -> position des
 *                                   véhicules mise à jour à 1 Hz
 *
 *  Modèle réseau :
 *    - Couche PHY/MAC : IEEE 802.11p (WIFI_STANDARD_80211p), canal de 10 MHz
 *      dans la bande 5,9 GHz (CCH 178), OFDM 6 Mbit/s, mode ad hoc (OCB-like).
 *    - Propagation : Two-Ray Ground + Nakagami-m (évanouissements), modèle
 *      classique pour les VANET urbains.
 *    - V2V : chaque véhicule diffuse des balises CAM (Cooperative Awareness
 *      Message) en broadcast UDP, à une fréquence configurable (1 à 10 Hz).
 *    - V2I : chaque véhicule envoie périodiquement un rapport unicast au RSU
 *      (Road Side Unit) le plus proche ; les RSU sont placés aux intersections.
 *    - I2V : chaque RSU diffuse périodiquement une alerte (DENM-like).
 *
 *  Métriques produites (CSV) :
 *    - PDR V2V dans un rayon R (taux de délivrance des balises)
 *    - PDR V2V par tranche de distance (0-50 m, 50-100 m, ...)
 *    - Délai moyen de bout en bout V2V / V2I / I2V
 *    - PDR et débit utile V2I (vers RSU) et I2V (depuis RSU)
 *    - Nombre de trames perdues au niveau PHY, par cause (collision, ...)
 *
 *  Compilation : voir build.sh (g++ contre les bibliothèques ns-3) ou copier
 *  ce fichier dans scratch/ d'une installation ns-3 et lancer
 *     ./ns3 run "vanet-sim --trace=mobility_40.tcl --nVehicles=40"
 * =============================================================================
 */

#include "ns3/applications-module.h"
#include "ns3/core-module.h"
#include "ns3/flow-monitor-module.h"
#include "ns3/internet-module.h"
#include "ns3/mobility-module.h"
#include "ns3/network-module.h"
#include "ns3/wifi-module.h"

#include <fstream>
#include <iomanip>
#include <map>
#include <sstream>

using namespace ns3;

NS_LOG_COMPONENT_DEFINE("VanetSim");

/* -------------------------------------------------------------------------- */
/*  En-tête applicatif commun aux messages VANET                              */
/* -------------------------------------------------------------------------- */
enum MsgType : uint8_t
{
    MSG_CAM = 1,  // balise V2V (broadcast)
    MSG_V2I = 2,  // rapport véhicule -> RSU (unicast)
    MSG_I2V = 3   // alerte RSU -> véhicules (broadcast)
};

class VanetHeader : public Header
{
  public:
    VanetHeader() = default;

    static TypeId GetTypeId()
    {
        static TypeId tid = TypeId("VanetHeader").SetParent<Header>().AddConstructor<VanetHeader>();
        return tid;
    }
    TypeId GetInstanceTypeId() const override { return GetTypeId(); }
    uint32_t GetSerializedSize() const override { return 1 + 4 + 4 + 8 + 8 + 8; }
    void Serialize(Buffer::Iterator i) const override
    {
        i.WriteU8(m_type);
        i.WriteHtonU32(m_src);
        i.WriteHtonU32(m_seq);
        i.WriteHtonU64(m_txTimeNs);
        i.WriteHtonU64(DoubleToBits(m_x));
        i.WriteHtonU64(DoubleToBits(m_y));
    }
    uint32_t Deserialize(Buffer::Iterator i) override
    {
        m_type = i.ReadU8();
        m_src = i.ReadNtohU32();
        m_seq = i.ReadNtohU32();
        m_txTimeNs = i.ReadNtohU64();
        m_x = BitsToDouble(i.ReadNtohU64());
        m_y = BitsToDouble(i.ReadNtohU64());
        return GetSerializedSize();
    }
    void Print(std::ostream& os) const override
    {
        os << "type=" << (int)m_type << " src=" << m_src << " seq=" << m_seq;
    }

    uint8_t m_type{MSG_CAM};
    uint32_t m_src{0};
    uint32_t m_seq{0};
    uint64_t m_txTimeNs{0};
    double m_x{0};
    double m_y{0};

  private:
    static uint64_t DoubleToBits(double d)
    {
        uint64_t u;
        std::memcpy(&u, &d, sizeof(u));
        return u;
    }
    static double BitsToDouble(uint64_t u)
    {
        double d;
        std::memcpy(&d, &u, sizeof(d));
        return d;
    }
};

/* -------------------------------------------------------------------------- */
/*  Collecte des statistiques                                                 */
/* -------------------------------------------------------------------------- */
struct Stats
{
    // V2V (CAM broadcast)
    uint64_t camSent{0};
    uint64_t camExpected{0};  // somme des voisins dans le rayon R à chaque émission
    uint64_t camRxInRange{0}; // réceptions depuis un émetteur situé à <= R
    uint64_t camRxTotal{0};
    double camDelaySum{0};
    std::map<int, std::pair<uint64_t, uint64_t>> camDistBins; // bin -> (expected, received)

    // V2I (unicast vers RSU)
    uint64_t v2iSent{0};
    uint64_t v2iRx{0};
    uint64_t v2iBytesRx{0};
    double v2iDelaySum{0};

    // I2V (broadcast RSU -> véhicules)
    uint64_t i2vSent{0};
    uint64_t i2vExpected{0};
    uint64_t i2vRx{0};
    double i2vDelaySum{0};

    // PHY
    std::map<std::string, uint64_t> phyDrops;
    uint64_t phyTx{0};
};

static Stats g_stats;
static double g_range = 250.0;    // rayon R d'évaluation du PDR V2V (m)
static double g_binWidth = 50.0;  // largeur des tranches de distance (m)
static double g_statsStart = 30.0; // on ignore la phase d'insertion des véhicules (0-30 s)
static NodeContainer g_vehicles;
static NodeContainer g_rsus;
static uint32_t g_camPayload = 200; // taille utile d'une CAM (octets)
static uint32_t g_v2iPayload = 500;
static uint32_t g_i2vPayload = 300;
static const uint16_t PORT_CAM = 9000;
static const uint16_t PORT_V2I = 9001;
static const uint16_t PORT_I2V = 9002;

static Vector
PosOf(Ptr<Node> n)
{
    return n->GetObject<MobilityModel>()->GetPosition();
}

static double
Dist(Ptr<Node> a, Ptr<Node> b)
{
    return CalculateDistance(PosOf(a), PosOf(b));
}

static bool
StatsActive()
{
    return Simulator::Now().GetSeconds() >= g_statsStart;
}

/* -------------------------------------------------------------------------- */
/*  Application CAM : diffusion périodique de balises V2V                     */
/* -------------------------------------------------------------------------- */
class CamApp : public Application
{
  public:
    CamApp(uint32_t id, Time interval, Time jitterMax)
        : m_id(id),
          m_interval(interval),
          m_jitterMax(jitterMax)
    {
    }

  private:
    void StartApplication() override
    {
        m_socket = Socket::CreateSocket(GetNode(), UdpSocketFactory::GetTypeId());
        m_socket->SetAllowBroadcast(true);
        m_socket->Bind();
        m_socket->Connect(InetSocketAddress(Ipv4Address("255.255.255.255"), PORT_CAM));
        // Désynchronisation initiale des véhicules (évite les collisions
        // systématiques) : premier envoi à un instant aléatoire dans [0, T].
        Ptr<UniformRandomVariable> u = CreateObject<UniformRandomVariable>();
        m_jitter = u;
        Simulator::Schedule(Seconds(u->GetValue(0.0, m_interval.GetSeconds())), &CamApp::Send, this);
    }
    void StopApplication() override
    {
        if (m_socket)
        {
            m_socket->Close();
        }
    }
    void Send()
    {
        Vector p = PosOf(GetNode());
        VanetHeader h;
        h.m_type = MSG_CAM;
        h.m_src = m_id;
        h.m_seq = m_seq++;
        h.m_txTimeNs = Simulator::Now().GetNanoSeconds();
        h.m_x = p.x;
        h.m_y = p.y;
        Ptr<Packet> pkt = Create<Packet>(g_camPayload);
        pkt->AddHeader(h);
        m_socket->Send(pkt);

        if (StatsActive())
        {
            g_stats.camSent++;
            // nombre de récepteurs attendus = véhicules dans le rayon R
            for (uint32_t i = 0; i < g_vehicles.GetN(); ++i)
            {
                if (i == m_id)
                {
                    continue;
                }
                double d = Dist(GetNode(), g_vehicles.Get(i));
                int bin = (int)(d / g_binWidth);
                if (d <= 2 * g_range)
                {
                    g_stats.camDistBins[bin].first++;
                }
                if (d <= g_range)
                {
                    g_stats.camExpected++;
                }
            }
        }
        // petit jitter autour de l'intervalle nominal
        Time next = m_interval + Seconds(m_jitter->GetValue(-m_jitterMax.GetSeconds(), m_jitterMax.GetSeconds()));
        Simulator::Schedule(next, &CamApp::Send, this);
    }

    uint32_t m_id;
    Time m_interval;
    Time m_jitterMax;
    uint32_t m_seq{0};
    Ptr<Socket> m_socket;
    Ptr<UniformRandomVariable> m_jitter;
};

/* -------------------------------------------------------------------------- */
/*  Application V2I : rapport périodique vers le RSU le plus proche           */
/* -------------------------------------------------------------------------- */
class V2iApp : public Application
{
  public:
    V2iApp(uint32_t id, Time interval, const std::vector<Ipv4Address>& rsuAddrs)
        : m_id(id),
          m_interval(interval),
          m_rsuAddrs(rsuAddrs)
    {
    }

  private:
    void StartApplication() override
    {
        m_socket = Socket::CreateSocket(GetNode(), UdpSocketFactory::GetTypeId());
        m_socket->Bind();
        Ptr<UniformRandomVariable> u = CreateObject<UniformRandomVariable>();
        Simulator::Schedule(Seconds(u->GetValue(0.0, m_interval.GetSeconds())), &V2iApp::Send, this);
    }
    void StopApplication() override
    {
        if (m_socket)
        {
            m_socket->Close();
        }
    }
    void Send()
    {
        // choix du RSU le plus proche (connu par ses balises / cartographie)
        uint32_t best = 0;
        double bestD = 1e12;
        for (uint32_t i = 0; i < g_rsus.GetN(); ++i)
        {
            double d = Dist(GetNode(), g_rsus.Get(i));
            if (d < bestD)
            {
                bestD = d;
                best = i;
            }
        }
        VanetHeader h;
        h.m_type = MSG_V2I;
        h.m_src = m_id;
        h.m_seq = m_seq++;
        h.m_txTimeNs = Simulator::Now().GetNanoSeconds();
        Ptr<Packet> pkt = Create<Packet>(g_v2iPayload);
        pkt->AddHeader(h);
        m_socket->SendTo(pkt, 0, InetSocketAddress(m_rsuAddrs[best], PORT_V2I));
        if (StatsActive())
        {
            g_stats.v2iSent++;
        }
        Simulator::Schedule(m_interval, &V2iApp::Send, this);
    }

    uint32_t m_id;
    Time m_interval;
    std::vector<Ipv4Address> m_rsuAddrs;
    uint32_t m_seq{0};
    Ptr<Socket> m_socket;
};

/* -------------------------------------------------------------------------- */
/*  Application I2V : alerte périodique diffusée par un RSU                   */
/* -------------------------------------------------------------------------- */
class I2vApp : public Application
{
  public:
    I2vApp(uint32_t id, Time interval)
        : m_id(id),
          m_interval(interval)
    {
    }

  private:
    void StartApplication() override
    {
        m_socket = Socket::CreateSocket(GetNode(), UdpSocketFactory::GetTypeId());
        m_socket->SetAllowBroadcast(true);
        m_socket->Bind();
        m_socket->Connect(InetSocketAddress(Ipv4Address("255.255.255.255"), PORT_I2V));
        Ptr<UniformRandomVariable> u = CreateObject<UniformRandomVariable>();
        Simulator::Schedule(Seconds(u->GetValue(0.0, m_interval.GetSeconds())), &I2vApp::Send, this);
    }
    void StopApplication() override
    {
        if (m_socket)
        {
            m_socket->Close();
        }
    }
    void Send()
    {
        VanetHeader h;
        h.m_type = MSG_I2V;
        h.m_src = m_id;
        h.m_seq = m_seq++;
        h.m_txTimeNs = Simulator::Now().GetNanoSeconds();
        Ptr<Packet> pkt = Create<Packet>(g_i2vPayload);
        pkt->AddHeader(h);
        m_socket->Send(pkt);
        if (StatsActive())
        {
            g_stats.i2vSent++;
            for (uint32_t i = 0; i < g_vehicles.GetN(); ++i)
            {
                if (Dist(GetNode(), g_vehicles.Get(i)) <= g_range)
                {
                    g_stats.i2vExpected++;
                }
            }
        }
        Simulator::Schedule(m_interval, &I2vApp::Send, this);
    }

    uint32_t m_id;
    Time m_interval;
    uint32_t m_seq{0};
    Ptr<Socket> m_socket;
};

/* -------------------------------------------------------------------------- */
/*  Récepteurs                                                                */
/* -------------------------------------------------------------------------- */
static void
RxCam(Ptr<Socket> sock)
{
    Address from;
    Ptr<Packet> pkt;
    Ptr<Node> me = sock->GetNode();
    while ((pkt = sock->RecvFrom(from)))
    {
        VanetHeader h;
        pkt->RemoveHeader(h);
        if (!StatsActive())
        {
            continue;
        }
        double d = CalculateDistance(PosOf(me), Vector(h.m_x, h.m_y, PosOf(me).z));
        double delay = (Simulator::Now().GetNanoSeconds() - h.m_txTimeNs) / 1e6; // ms
        g_stats.camRxTotal++;
        g_stats.camDelaySum += delay;
        int bin = (int)(d / g_binWidth);
        if (d <= 2 * g_range)
        {
            g_stats.camDistBins[bin].second++;
        }
        if (d <= g_range)
        {
            g_stats.camRxInRange++;
        }
    }
}

static void
RxV2i(Ptr<Socket> sock)
{
    Address from;
    Ptr<Packet> pkt;
    while ((pkt = sock->RecvFrom(from)))
    {
        VanetHeader h;
        pkt->RemoveHeader(h);
        if (!StatsActive())
        {
            continue;
        }
        g_stats.v2iRx++;
        g_stats.v2iBytesRx += pkt->GetSize();
        g_stats.v2iDelaySum += (Simulator::Now().GetNanoSeconds() - h.m_txTimeNs) / 1e6;
    }
}

static void
RxI2v(Ptr<Socket> sock)
{
    Address from;
    Ptr<Packet> pkt;
    Ptr<Node> me = sock->GetNode();
    while ((pkt = sock->RecvFrom(from)))
    {
        VanetHeader h;
        pkt->RemoveHeader(h);
        if (!StatsActive())
        {
            continue;
        }
        double d = Dist(me, g_rsus.Get(h.m_src));
        if (d <= g_range)
        {
            g_stats.i2vRx++;
            g_stats.i2vDelaySum += (Simulator::Now().GetNanoSeconds() - h.m_txTimeNs) / 1e6;
        }
    }
}

/* -------------------------------------------------------------------------- */
/*  Traces PHY : pertes par cause (collisions, signal trop faible...)         */
/* -------------------------------------------------------------------------- */
static void
PhyRxDropTrace(Ptr<const Packet> p, WifiPhyRxfailureReason reason)
{
    if (!StatsActive())
    {
        return;
    }
    std::ostringstream os;
    os << reason;
    g_stats.phyDrops[os.str()]++;
}

static void
PhyTxBeginTrace(Ptr<const Packet> p, double txPowerW)
{
    if (StatsActive())
    {
        g_stats.phyTx++;
    }
}

static void
PrintProgress(double t)
{
    std::cout << "PROGRESS " << t << " v2vPdr="
              << (g_stats.camExpected ? 100.0 * g_stats.camRxInRange / g_stats.camExpected : 0.0)
              << " v2iPdr=" << (g_stats.v2iSent ? 100.0 * g_stats.v2iRx / g_stats.v2iSent : 0.0) << std::endl;
}

/* -------------------------------------------------------------------------- */
/*  Programme principal                                                       */
/* -------------------------------------------------------------------------- */
int
main(int argc, char* argv[])
{
    std::string trace = "mobility_40.tcl";
    uint32_t nVehicles = 40;
    double simTime = 100.0;
    double beaconHz = 10.0;    // fréquence des CAM (Hz)
    double txPowerDbm = 20.0;  // puissance d'émission (dBm) – 802.11p : 10..33 dBm
    double v2iInterval = 1.0;  // s
    double i2vInterval = 1.0;  // s
    uint32_t nRsu = 4;
    double areaSize = 800.0;   // côté de la zone SUMO (m)
    std::string dataRate = "OfdmRate6MbpsBW10MHz";
    std::string outCsv = "results.csv";
    std::string label = "run";
    uint32_t seed = 1;
    bool useNakagami = true;
    bool progress = false;    // affiche "PROGRESS t" chaque seconde (pour l'interface)

    CommandLine cmd(__FILE__);
    cmd.AddValue("trace", "Fichier de mobilité ns-2 produit par SUMO/traceExporter", trace);
    cmd.AddValue("nVehicles", "Nombre de véhicules (nœuds dans la trace)", nVehicles);
    cmd.AddValue("simTime", "Durée de simulation (s)", simTime);
    cmd.AddValue("beaconHz", "Fréquence des balises CAM (Hz)", beaconHz);
    cmd.AddValue("txPower", "Puissance d'émission (dBm)", txPowerDbm);
    cmd.AddValue("v2iInterval", "Période des rapports V2I (s)", v2iInterval);
    cmd.AddValue("i2vInterval", "Période des alertes I2V (s)", i2vInterval);
    cmd.AddValue("nRsu", "Nombre de RSU (1 ou 4)", nRsu);
    cmd.AddValue("range", "Rayon R d'évaluation du PDR (m)", g_range);
    cmd.AddValue("statsStart", "Début de la fenêtre de mesure (s)", g_statsStart);
    cmd.AddValue("areaSize", "Taille de la zone (m)", areaSize);
    cmd.AddValue("camPayload", "Charge utile CAM (octets)", g_camPayload);
    cmd.AddValue("dataRate", "Mode PHY 802.11p", dataRate);
    cmd.AddValue("nakagami", "Activer l'évanouissement Nakagami", useNakagami);
    cmd.AddValue("out", "Fichier CSV de sortie (ajout)", outCsv);
    cmd.AddValue("label", "Étiquette de la série d'expériences", label);
    cmd.AddValue("seed", "Graine aléatoire", seed);
    cmd.AddValue("progress", "Afficher la progression chaque seconde", progress);
    cmd.Parse(argc, argv);

    RngSeedManager::SetSeed(12345);
    RngSeedManager::SetRun(seed);

    /* ---------------- Nœuds ---------------- */
    g_vehicles.Create(nVehicles);
    g_rsus.Create(nRsu);

    /* ---------------- Mobilité ---------------- */
    // Véhicules : trace SUMO (positions mises à jour par Ns2MobilityHelper)
    Ns2MobilityHelper ns2(trace);
    ns2.Install(g_vehicles.Begin(), g_vehicles.End());

    // RSU : fixes, aux intersections (mât de 5 m)
    MobilityHelper rsuMob;
    Ptr<ListPositionAllocator> pos = CreateObject<ListPositionAllocator>();
    if (nRsu == 1)
    {
        pos->Add(Vector(areaSize / 2, areaSize / 2, 5.0));
    }
    else
    {
        double q = areaSize / 4;
        pos->Add(Vector(q, q, 5.0));
        pos->Add(Vector(3 * q, q, 5.0));
        pos->Add(Vector(q, 3 * q, 5.0));
        pos->Add(Vector(3 * q, 3 * q, 5.0));
        for (uint32_t i = 4; i < nRsu; ++i)
        {
            pos->Add(Vector(areaSize / 2, areaSize / 2, 5.0));
        }
    }
    rsuMob.SetPositionAllocator(pos);
    rsuMob.SetMobilityModel("ns3::ConstantPositionMobilityModel");
    rsuMob.Install(g_rsus);

    /* ---------------- PHY / MAC 802.11p ---------------- */
    YansWifiChannelHelper chan;
    chan.SetPropagationDelay("ns3::ConstantSpeedPropagationDelayModel");
    chan.AddPropagationLoss("ns3::TwoRayGroundPropagationLossModel",
                            "Frequency", DoubleValue(5.89e9),
                            "HeightAboveZ", DoubleValue(1.5));
    if (useNakagami)
    {
        chan.AddPropagationLoss("ns3::NakagamiPropagationLossModel");
    }
    YansWifiPhyHelper phy;
    phy.SetChannel(chan.Create());
    phy.Set("TxPowerStart", DoubleValue(txPowerDbm));
    phy.Set("TxPowerEnd", DoubleValue(txPowerDbm));
    // canal 178 (CCH, 5,89 GHz), largeur 10 MHz
    phy.Set("ChannelSettings", StringValue("{178, 10, BAND_5GHZ, 0}"));

    WifiHelper wifi;
    wifi.SetStandard(WIFI_STANDARD_80211p);
    wifi.SetRemoteStationManager("ns3::ConstantRateWifiManager",
                                 "DataMode", StringValue(dataRate),
                                 "ControlMode", StringValue(dataRate));
    WifiMacHelper mac;
    mac.SetType("ns3::AdhocWifiMac");

    NodeContainer all;
    all.Add(g_vehicles);
    all.Add(g_rsus);
    NetDeviceContainer devs = wifi.Install(phy, mac, all);

    /* ---------------- Pile IP ---------------- */
    InternetStackHelper stack;
    stack.Install(all);
    Ipv4AddressHelper ipv4;
    ipv4.SetBase("10.1.0.0", "255.255.0.0");
    Ipv4InterfaceContainer ifs = ipv4.Assign(devs);
    std::vector<Ipv4Address> rsuAddrs;
    for (uint32_t i = 0; i < nRsu; ++i)
    {
        rsuAddrs.push_back(ifs.GetAddress(nVehicles + i));
    }

    /* ---------------- Applications ---------------- */
    Time camInterval = Seconds(1.0 / beaconHz);
    for (uint32_t i = 0; i < nVehicles; ++i)
    {
        Ptr<Node> v = g_vehicles.Get(i);

        // sockets de réception
        Ptr<Socket> rxCam = Socket::CreateSocket(v, UdpSocketFactory::GetTypeId());
        rxCam->Bind(InetSocketAddress(Ipv4Address::GetAny(), PORT_CAM));
        rxCam->SetRecvCallback(MakeCallback(&RxCam));
        Ptr<Socket> rxI2v = Socket::CreateSocket(v, UdpSocketFactory::GetTypeId());
        rxI2v->Bind(InetSocketAddress(Ipv4Address::GetAny(), PORT_I2V));
        rxI2v->SetRecvCallback(MakeCallback(&RxI2v));

        // émission CAM + V2I
        Ptr<CamApp> cam = CreateObject<CamApp>(i, camInterval, camInterval * 0.05);
        v->AddApplication(cam);
        cam->SetStartTime(Seconds(1.0));
        cam->SetStopTime(Seconds(simTime));
        Ptr<V2iApp> v2i = CreateObject<V2iApp>(i, Seconds(v2iInterval), rsuAddrs);
        v->AddApplication(v2i);
        v2i->SetStartTime(Seconds(1.0));
        v2i->SetStopTime(Seconds(simTime));
    }
    for (uint32_t i = 0; i < nRsu; ++i)
    {
        Ptr<Node> r = g_rsus.Get(i);
        Ptr<Socket> rx = Socket::CreateSocket(r, UdpSocketFactory::GetTypeId());
        rx->Bind(InetSocketAddress(Ipv4Address::GetAny(), PORT_V2I));
        rx->SetRecvCallback(MakeCallback(&RxV2i));
        Ptr<I2vApp> app = CreateObject<I2vApp>(i, Seconds(i2vInterval));
        r->AddApplication(app);
        app->SetStartTime(Seconds(1.0));
        app->SetStopTime(Seconds(simTime));
    }

    /* ---------------- Traces PHY ---------------- */
    Config::ConnectWithoutContext("/NodeList/*/DeviceList/*/$ns3::WifiNetDevice/Phy/PhyRxDrop",
                                  MakeCallback(&PhyRxDropTrace));
    Config::ConnectWithoutContext("/NodeList/*/DeviceList/*/$ns3::WifiNetDevice/Phy/PhyTxBegin",
                                  MakeCallback(&PhyTxBeginTrace));

    /* ---------------- FlowMonitor (flux unicast V2I) ---------------- */
    FlowMonitorHelper fmh;
    Ptr<FlowMonitor> fm = fmh.InstallAll();

    if (progress)
    {
        for (double t = 1.0; t <= simTime; t += 1.0)
        {
            Simulator::Schedule(Seconds(t), &PrintProgress, t);
        }
    }
    Simulator::Stop(Seconds(simTime));
    Simulator::Run();

    /* ---------------- Résultats ---------------- */
    double statsDur = simTime - g_statsStart;
    double pdrV2v = g_stats.camExpected ? 100.0 * g_stats.camRxInRange / g_stats.camExpected : 0;
    double delayV2v = g_stats.camRxTotal ? g_stats.camDelaySum / g_stats.camRxTotal : 0;
    double pdrV2i = g_stats.v2iSent ? 100.0 * g_stats.v2iRx / g_stats.v2iSent : 0;
    double delayV2i = g_stats.v2iRx ? g_stats.v2iDelaySum / g_stats.v2iRx : 0;
    double thrV2i = 8.0 * g_stats.v2iBytesRx / statsDur / 1e3; // kbit/s agrégé
    double pdrI2v = g_stats.i2vExpected ? 100.0 * g_stats.i2vRx / g_stats.i2vExpected : 0;
    double delayI2v = g_stats.i2vRx ? g_stats.i2vDelaySum / g_stats.i2vRx : 0;
    // charge canal offerte (bit/s) : trames PHY émises * taille moyenne
    double offeredKbps = 8.0 * g_stats.phyTx * (g_camPayload + 33 + 28 + 36) / statsDur / 1e3;

    uint64_t dropCollision = 0;
    uint64_t dropWeak = 0;
    uint64_t dropOther = 0;
    for (auto& kv : g_stats.phyDrops)
    {
        if (kv.first == "RXING" || kv.first == "TXING" || kv.first == "BUSY_DECODING_PREAMBLE" ||
            kv.first == "RECEPTION_ABORTED_BY_TX" || kv.first == "PREAMBLE_DETECTION_PACKET_SWITCH")
        {
            dropCollision += kv.second;
        }
        else if (kv.first == "PREAMBLE_DETECT_FAILURE")
        {
            dropWeak += kv.second;
        }
        else
        {
            dropOther += kv.second;
        }
    }

    std::cout << std::fixed << std::setprecision(2);
    std::cout << "=== " << label << " | N=" << nVehicles << " beacon=" << beaconHz << "Hz tx=" << txPowerDbm
              << "dBm seed=" << seed << " ===\n"
              << "V2V  CAM émises=" << g_stats.camSent << " attendues(R<=" << g_range << ")=" << g_stats.camExpected
              << " reçues=" << g_stats.camRxInRange << " PDR=" << pdrV2v << "% délai=" << delayV2v << " ms\n"
              << "V2I  envoyés=" << g_stats.v2iSent << " reçus=" << g_stats.v2iRx << " PDR=" << pdrV2i
              << "% délai=" << delayV2i << " ms débit=" << thrV2i << " kbit/s\n"
              << "I2V  attendus=" << g_stats.i2vExpected << " reçus=" << g_stats.i2vRx << " PDR=" << pdrI2v
              << "% délai=" << delayI2v << " ms\n"
              << "PHY  trames émises=" << g_stats.phyTx << " pertes collision=" << dropCollision
              << " signal faible=" << dropWeak << " autres=" << dropOther << "\n";
    for (auto& kv : g_stats.phyDrops)
    {
        std::cout << "     drop[" << kv.first << "]=" << kv.second << "\n";
    }

    // CSV résumé (une ligne par run)
    bool newFile = !std::ifstream(outCsv).good();
    std::ofstream csv(outCsv, std::ios::app);
    if (newFile)
    {
        csv << "label,nVehicles,beaconHz,txPower,nRsu,seed,camSent,camExpected,camRx,pdrV2v,delayV2v,"
               "v2iSent,v2iRx,pdrV2i,delayV2i,thrV2iKbps,i2vExpected,i2vRx,pdrI2v,delayI2v,"
               "phyTx,dropCollision,dropWeak,dropOther,offeredKbps\n";
    }
    csv << label << "," << nVehicles << "," << beaconHz << "," << txPowerDbm << "," << nRsu << "," << seed << ","
        << g_stats.camSent << "," << g_stats.camExpected << "," << g_stats.camRxInRange << "," << pdrV2v << ","
        << delayV2v << "," << g_stats.v2iSent << "," << g_stats.v2iRx << "," << pdrV2i << "," << delayV2i << ","
        << thrV2i << "," << g_stats.i2vExpected << "," << g_stats.i2vRx << "," << pdrI2v << "," << delayI2v << ","
        << g_stats.phyTx << "," << dropCollision << "," << dropWeak << "," << dropOther << "," << offeredKbps
        << "\n";
    csv.close();

    // CSV PDR par distance
    std::string distCsv = outCsv.substr(0, outCsv.find_last_of('.')) + "_distance.csv";
    bool newDist = !std::ifstream(distCsv).good();
    std::ofstream dcsv(distCsv, std::ios::app);
    if (newDist)
    {
        dcsv << "label,nVehicles,beaconHz,txPower,seed,distMin,distMax,expected,received,pdr\n";
    }
    for (auto& kv : g_stats.camDistBins)
    {
        double p = kv.second.first ? 100.0 * kv.second.second / kv.second.first : 0;
        dcsv << label << "," << nVehicles << "," << beaconHz << "," << txPowerDbm << "," << seed << ","
             << kv.first * g_binWidth << "," << (kv.first + 1) * g_binWidth << "," << kv.second.first << ","
             << kv.second.second << "," << p << "\n";
    }
    dcsv.close();

    Simulator::Destroy();
    return 0;
}
