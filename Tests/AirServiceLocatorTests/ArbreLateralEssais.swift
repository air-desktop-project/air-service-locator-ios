import Foundation
import Testing
@testable import AirServiceLocator

/// L'arbre de la barre latérale du Mac (``ArbreLateral``) : ce qu'il range
/// sous chaque entrée, la sélection qui survit à une relecture, et celle
/// qui revient au parent quand son objet disparaît.
struct ArbreLateralEssais {
    private static func id(_ genre: Genre, _ octet: UInt8) -> Identifiant {
        Identifiant(genre: genre, octets: [UInt8](repeating: octet, count: 16))
    }

    private static let m1 = id(.machine, 1), m2 = id(.machine, 2)
    private static let d1 = id(.domaine, 1)
    private static let n1 = id(.annuaire, 1), n2 = id(.annuaire, 2)
    private static let moi = id(.utilisateur, 1), autre = id(.utilisateur, 2)

    /// Un arbre lu de bout en bout : deux machines, un domaine, une paire,
    /// une inscription, sur un annuaire qui sert toute la fédération.
    private static func arbreLu() -> ArbreLateral {
        ArbreLateral(machines: [m1, m2], appareils: [], acces: [], domaines: [d1], paires: [n1], inscriptions: [n2],
                     federation: true, annuaireLocal: true, administration: true)
    }

    // MARK: - Les enfants

    @Test func chaqueObjetEstUnEnfantDeSonEntree() {
        let arbre = Self.arbreLu()
        #expect(arbre.enfants(de: .machines) == [.machine(Self.m1), .machine(Self.m2)])
        #expect(arbre.enfants(de: .domaines) == [.domaine(Self.d1)])
        #expect(arbre.enfants(de: .annuaireLocal) == [.paire(Self.n1)])
        #expect(arbre.enfants(de: .administration) == [.inscription(Self.n2)])
        #expect(arbre.enfants(de: .compte).isEmpty)
        #expect(arbre.enfants(de: .machine(Self.m1)).isEmpty)
        // Chaque enfant a pour parent l'entrée qui le range.
        for parent in [PageLaterale.machines, .appareils, .acces, .domaines, .annuaireLocal, .administration] {
            #expect(arbre.enfants(de: parent).allSatisfy { $0.parent == parent })
        }
    }

    /// Sous un domaine, ses machines (0.36.0) : un troisième rang, dont le
    /// parent est le domaine — pas « Machines ».
    @Test func lesMachinesSontSousLeurDomaine() {
        var arbre = Self.arbreLu()
        arbre.machinesDesDomaines = [Self.d1: [Self.m2, Self.m1]]
        let enfants = arbre.enfants(de: .domaine(Self.d1))
        #expect(enfants == [.machineDuDomaine(domaine: Self.d1, machine: Self.m2),
                            .machineDuDomaine(domaine: Self.d1, machine: Self.m1)])
        #expect(enfants.allSatisfy { $0.parent == .domaine(Self.d1) })
        #expect(enfants.allSatisfy { $0.estDeLaFederation })
    }

    /// Une machine sortie du domaine renvoie au domaine ; un domaine pas
    /// encore lu en détail garde la sélection ; le domaine disparu renvoie
    /// à « Domaines ».
    @Test func uneMachineSortieDuDomaineRenvoieAuDomaine() {
        var arbre = Self.arbreLu()
        let page = PageLaterale.machineDuDomaine(domaine: Self.d1, machine: Self.m2)
        #expect(arbre.retenue(page) == page)
        arbre.machinesDesDomaines = [Self.d1: [Self.m2]]
        #expect(arbre.retenue(page) == page)
        arbre.machinesDesDomaines = [Self.d1: [Self.m1]]
        #expect(arbre.retenue(page) == .domaine(Self.d1))
        arbre.domaines = []
        #expect(arbre.retenue(page) == .domaines)
    }

    /// Une branche jamais lue n'a pas d'enfants à dessiner — et n'est pas
    /// pour autant vide (plus bas).
    @Test func uneBrancheNonLueNaPasDEnfants() {
        #expect(ArbreLateral().enfants(de: .domaines).isEmpty)
    }

    // MARK: - La sélection

    /// La relève remplace les listes par des listes neuves, mêmes
    /// identifiants : la sélection reste où elle est.
    @Test func laSelectionSurvitALaReleve() {
        var arbre = Self.arbreLu()
        #expect(arbre.retenue(.machine(Self.m2)) == .machine(Self.m2))
        arbre.machines = [Self.m2, Self.m1]   // relue, dans un autre ordre
        #expect(arbre.retenue(.machine(Self.m2)) == .machine(Self.m2))
        #expect(arbre.retenue(.domaine(Self.d1)) == .domaine(Self.d1))
        #expect(arbre.retenue(.inscription(Self.n2)) == .inscription(Self.n2))
        #expect(arbre.retenue(.machines) == .machines)
    }

    /// L'objet disparu renvoie à son parent : la machine oubliée à
    /// « Machines », le domaine supprimé à « Domaines », l'inscription
    /// décidée à « Administration ».
    @Test func unObjetDisparuRenvoieAuParent() {
        var arbre = Self.arbreLu()
        arbre.machines = [Self.m1]
        #expect(arbre.retenue(.machine(Self.m2)) == .machines)
        arbre.domaines = []
        #expect(arbre.retenue(.domaine(Self.d1)) == .domaines)
        arbre.inscriptions = []
        #expect(arbre.retenue(.inscription(Self.n2)) == .administration)
        arbre.paires = []
        #expect(arbre.retenue(.paire(Self.n1)) == .annuaireLocal)
    }

    /// Tant qu'une branche n'est pas lue, sa sélection est gardée : la
    /// fenêtre rouverte sur un domaine ne saute pas au parent le temps que
    /// la liste arrive. Une relecture qui échoue garde l'ancienne liste —
    /// elle ne remet pas `nil`, et la sélection tient aussi.
    @Test func uneBrancheNonLueGardeLaSelection() {
        var arbre = Self.arbreLu()
        arbre.domaines = nil
        #expect(arbre.retenue(.domaine(Self.d1)) == .domaine(Self.d1))
        arbre.machines = nil
        #expect(arbre.retenue(.machine(Self.m2)) == .machine(Self.m2))
    }

    /// Le parent lui-même disparu — un annuaire qui ne sert plus la
    /// fédération, un compte qui n'administre plus les racines — : on remonte
    /// jusqu'au compte.
    @Test func sansLeParentOnRemonteAuCompte() {
        var arbre = Self.arbreLu()
        arbre.administration = false
        #expect(arbre.retenue(.inscription(Self.n2)) == .compte)
        #expect(arbre.retenue(.administration) == .compte)
        #expect(arbre.retenue(.paire(Self.n1)) == .paire(Self.n1))
        arbre.federation = false
        #expect(arbre.retenue(.domaine(Self.d1)) == .compte)
        #expect(arbre.retenue(.paire(Self.n1)) == .compte)
        #expect(arbre.retenue(nil) == .compte)
    }

    /// Le widget ouvre la fenêtre SUR une machine qu'il montre : elle est
    /// dans l'arbre, la page reste la sienne.
    @Test func leWidgetOuvreSurUneMachine() {
        #expect(Self.arbreLu().retenue(.machine(Self.m1)) == .machine(Self.m1))
    }

    @Test func laBarreDOutilsSuitLaFederation() {
        #expect(!PageLaterale.machines.estDeLaFederation)
        #expect(!PageLaterale.appareil(Self.m1).estDeLaFederation)
        #expect(!PageLaterale.unAcces(Self.m1).estDeLaFederation)
        #expect(PageLaterale.domaine(Self.d1).estDeLaFederation)
        #expect(PageLaterale.paire(Self.n1).estDeLaFederation)
        #expect(PageLaterale.inscription(Self.n2).estDeLaFederation)
    }

    // MARK: - Les branches

    /// Sous « Appareils » : les vivants, et les révoqués si le réglage de la
    /// page les montre — révoquer un appareil masqué renvoie sa page au
    /// parent.
    @Test func lesRevoquesSuiventLeReglage() {
        let vivant = Appareil(id: Self.id(.appareil, 1), nom: "iPhone")
        let revoque = Appareil(id: Self.id(.appareil, 2), nom: "iPad", revoqueLe: Date(timeIntervalSince1970: 1_700_000_000))
        #expect(ArbreLateral.appareils([vivant, revoque], revoquesVisibles: false).map(\.id) == [vivant.id])
        #expect(ArbreLateral.appareils([vivant, revoque], revoquesVisibles: true).map(\.id) == [vivant.id, revoque.id])
        let arbre = ArbreLateral(appareils: ArbreLateral.appareils([vivant, revoque], revoquesVisibles: false).map(\.id))
        #expect(arbre.retenue(.appareil(revoque.id)) == .appareils)
    }

    /// Sous « Accès » : ceux qui tiennent, accordés par moi d'abord.
    @Test func lesAccesRevoquesNeSontPasDesEntrees() {
        func acces(_ octet: UInt8, par: Identifiant, a: Identifiant, revoque: Bool = false) -> Autorisation {
            Autorisation(id: Self.id(.autorisation, octet), accordeePar: par, accordeeA: a, portee: .tout, etiquette: "",
                         accordeeLe: Date(timeIntervalSince1970: 1_700_000_000),
                         revoqueeLe: revoque ? Date(timeIntervalSince1970: 1_700_000_100) : nil)
        }
        let recue = acces(1, par: Self.autre, a: Self.moi)
        let donnee = acces(2, par: Self.moi, a: Self.autre)
        let retiree = acces(3, par: Self.moi, a: Self.autre, revoque: true)
        #expect(ArbreLateral.acces([recue, donnee, retiree], moi: Self.moi).map(\.id) == [donnee.id, recue.id])
    }

    /// Sous « Annuaire local » : un titulaire par paire ; ni le second
    /// membre, ni une paire retirée, ni une déclaration pas encore présentée.
    @Test func lesPairesSontLeursTitulaires() {
        let titulaire = AnnuaireLocal(membre: Self.n1, annuaire: Self.n1, etat: .acceptee, adresse: "[2001:db8::1]:6630", expireLe: nil)
        let second = AnnuaireLocal(membre: Self.n2, annuaire: Self.n1, etat: .acceptee, adresse: "[2001:db8::2]:6630", expireLe: nil)
        let retiree = AnnuaireLocal(membre: Self.id(.annuaire, 3), annuaire: Self.id(.annuaire, 3), etat: .retiree, adresse: "[2001:db8::3]:6630", expireLe: nil)
        let declaree = AnnuaireLocal(membre: nil, annuaire: nil, etat: .attendue, adresse: "[2001:db8::4]:6630", expireLe: nil)
        #expect(ArbreLateral.paires([titulaire, second, retiree, declaree]).compactMap(\.membre) == [Self.n1])
    }

    // MARK: - Les adresses d'une machine

    private static func service(_ octet: UInt8, vivant: Bool = true, vuDepuis: String?, candidats: [String]) -> Service {
        Service(id: id(.service, octet), nom: "s\(octet)", points: [PointEcoute(protocole: .tcp, port: 443)],
                etat: vivant ? .annonce(depuis: Date(timeIntervalSince1970: 1_700_000_000)) : .parti(volontaire: true, le: nil),
                joignabilite: [:],
                candidats: candidats.map { Candidat(protocole: .tcp, adresse: $0, port: 443, origine: .reflexif) },
                diagnostic: Diagnostic(vuDepuis: vuDepuis))
    }

    /// Les adresses observées des services vivants — `vu_depuis` et les
    /// candidats —, sans port, sans doublon, IPv6 d'abord.
    @Test func lesAdressesViennentDesServicesVivants() {
        let machine = Machine(id: Self.m1, nom: "helium", capacites: [.annonce], cle: .enrolee(le: nil), services: [
            Self.service(1, vuDepuis: "203.0.113.4:61003", candidats: ["203.0.113.4"]),
            Self.service(2, vuDepuis: "[2001:db8::1c2d]:51840", candidats: ["2001:DB8::1C2D", "2001:db8::77"]),
            Self.service(3, vivant: false, vuDepuis: "198.51.100.9:4000", candidats: ["198.51.100.9"]),
        ])
        #expect(machine.adresses == ["2001:db8::1c2d", "2001:db8::77", "203.0.113.4"])
    }

    /// Sans service vivant, aucune adresse : l'écran dit « aucune connue »,
    /// il n'en invente pas.
    @Test func sansServiceVivantAucuneAdresse() {
        let machine = Machine(id: Self.m2, nom: "neon", capacites: [.lecture], cle: .enrolee(le: nil), services: [
            Self.service(4, vivant: false, vuDepuis: nil, candidats: []),
        ])
        #expect(machine.adresses.isEmpty)
    }

    @Test func lAdresseSePriveDeSonPort() {
        #expect(Machine.adresseSansPort("[2001:db8::1]:6630") == "2001:db8::1")
        #expect(Machine.adresseSansPort("203.0.113.4:61003") == "203.0.113.4")
        #expect(Machine.adresseSansPort("2001:db8::1") == "2001:db8::1")
        #expect(Machine.adresseSansPort("203.0.113.4") == "203.0.113.4")
    }
}
