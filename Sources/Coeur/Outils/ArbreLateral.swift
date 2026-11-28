import Foundation

/// Une page de la fenêtre du Mac : ce qu'ouvre une entrée de la barre
/// latérale, et ce que la vue détail montre.
///
/// # Pourquoi dans le cœur
///
/// La fenêtre n'existe que sur le Mac, mais les essais tournent sur la cible
/// iOS (`AirServiceLocatorTests`) : ce qui décide de l'arbre — quelles
/// entrées existent, où revient une sélection dont l'objet a disparu — vit
/// donc ici, sans SwiftUI, et la barre latérale ne fait que le dessiner. Le
/// même partage que ``LienDeLaCommande``.
///
/// # Un nœud et ses enfants
///
/// Chaque page à identifiant (`machine`, `appareil`…) est l'enfant d'une
/// page sans identifiant (`machines`, `appareils`…) : ``parent`` le dit, et
/// c'est là que revient la sélection quand l'objet disparaît.
///
/// **Un troisième rang** (0.36.0) : sous chaque domaine, les machines qui y
/// sont rangées — ``machineDuDomaine(domaine:machine:)``, dont le parent
/// est le domaine.
enum PageLaterale: Hashable, Sendable {
    case compte
    /// Toutes les machines, en tableau.
    case machines
    case machine(Identifiant)
    case appareils
    case appareil(Identifiant)
    case acces
    /// Un accès, accordé ou reçu (`g-…`).
    case unAcces(Identifiant)
    case domaines
    case domaine(Identifiant)
    /// Une machine rangée dans un domaine, sous lui dans l'arbre.
    ///
    /// Pas ``machine(_:)`` : une machine à moi serait alors deux lignes au
    /// même `tag` — sous « Machines » et sous son domaine —, et la liste ne
    /// saurait laquelle surligner. Et une machine d'un autre compte n'est
    /// pas sous « Machines » : la page qu'elle ouvre n'est pas la même.
    case machineDuDomaine(domaine: Identifiant, machine: Identifiant)
    case annuaireLocal
    /// Une paire, désignée par son titulaire (`n-…`).
    case paire(Identifiant)
    case administration
    /// Une inscription en attente, désignée par son membre (`n-…`).
    case inscription(Identifiant)

    /// L'entrée sous laquelle celle-ci se range dans l'arbre ; `nil` pour
    /// une entrée de premier rang.
    var parent: PageLaterale? {
        switch self {
        case .machine: .machines
        case .appareil: .appareils
        case .unAcces: .acces
        case .domaine: .domaines
        case let .machineDuDomaine(domaine, _): .domaine(domaine)
        case .paire: .annuaireLocal
        case .inscription: .administration
        case .compte, .machines, .appareils, .acces, .domaines, .annuaireLocal, .administration: nil
        }
    }

    /// Les pages de la fédération portent leurs propres gestes dans la barre
    /// d'outils ; celles du compte et des machines, ceux qui ajoutent une
    /// machine.
    var estDeLaFederation: Bool {
        switch self {
        case .domaines, .domaine, .machineDuDomaine, .annuaireLocal, .paire, .administration, .inscription: true
        case .compte, .machines, .machine, .appareils, .appareil, .acces, .unAcces: false
        }
    }
}

/// Ce que la barre latérale montre : les entrées de premier rang, et sous
/// chacune, ses enfants dans l'ordre de l'écran.
///
/// # « Pas encore lu » n'est pas « vide »
///
/// Une branche vaut `nil` tant que sa liste n'a pas été lue — les domaines,
/// les paires et les inscriptions arrivent après les machines. Une sélection
/// sous une branche `nil` est **gardée** : la fenêtre ouverte sur un domaine
/// ne doit pas sauter au parent le temps que la liste arrive. Une branche
/// lue et vide, elle, renvoie au parent.
///
/// Une relecture qui échoue ne remplace pas la liste qu'on avait
/// (``Donnees``, ``LectureDeLaFederation``) : la sélection survit à la
/// panne comme à la relève.
struct ArbreLateral: Equatable, Sendable {
    var machines: [Identifiant]? = nil
    var appareils: [Identifiant]? = nil
    var acces: [Identifiant]? = nil
    var domaines: [Identifiant]? = nil
    /// Les machines rangées dans chaque domaine, dans l'ordre de sa page. Un
    /// domaine absent de la table n'a pas été lu en détail : comme une
    /// branche `nil`, il garde la sélection.
    var machinesDesDomaines: [Identifiant: [Identifiant]] = [:]
    var paires: [Identifiant]? = nil
    var inscriptions: [Identifiant]? = nil

    /// L'annuaire sert-il les domaines (0.23.0) ? Sans eux, pas de
    /// fédération dans la barre latérale.
    var federation = false
    /// Les annuaires locaux (0.27.0).
    var annuaireLocal = false
    /// Ce compte administre-t-il les racines ?
    var administration = false

    /// Les enfants d'une entrée, dans l'ordre de l'écran ; `[]` pour une
    /// entrée sans enfants ou une branche pas encore lue.
    func enfants(de page: PageLaterale) -> [PageLaterale] {
        switch page {
        case .machines: (machines ?? []).map(PageLaterale.machine)
        case .appareils: (appareils ?? []).map(PageLaterale.appareil)
        case .acces: (acces ?? []).map(PageLaterale.unAcces)
        case .domaines: (domaines ?? []).map(PageLaterale.domaine)
        case let .domaine(d): (machinesDesDomaines[d] ?? []).map { .machineDuDomaine(domaine: d, machine: $0) }
        case .annuaireLocal: (paires ?? []).map(PageLaterale.paire)
        case .administration: (inscriptions ?? []).map(PageLaterale.inscription)
        default: []
        }
    }

    /// L'entrée existe-t-elle dans l'arbre ? Une branche pas encore lue
    /// contient tout ce qu'on lui prête (voir plus haut).
    func contient(_ page: PageLaterale) -> Bool {
        switch page {
        case .compte, .machines, .appareils, .acces: true
        case .domaines: federation
        case .annuaireLocal: federation && annuaireLocal
        case .administration: federation && annuaireLocal && administration
        case let .machine(id): machines?.contains(id) ?? true
        case let .appareil(id): appareils?.contains(id) ?? true
        case let .unAcces(id): acces?.contains(id) ?? true
        case let .domaine(id): contient(.domaines) && (domaines?.contains(id) ?? true)
        case let .machineDuDomaine(d, m): contient(.domaine(d)) && (machinesDesDomaines[d]?.contains(m) ?? true)
        case let .paire(id): contient(.annuaireLocal) && (paires?.contains(id) ?? true)
        case let .inscription(id): contient(.administration) && (inscriptions?.contains(id) ?? true)
        }
    }

    /// La sélection après une relecture : elle-même si son entrée est
    /// encore là, sinon son parent, sinon le compte. Aucune sélection : le
    /// compte, la page d'ouverture.
    func retenue(_ page: PageLaterale?) -> PageLaterale {
        var courante = page ?? .compte
        while !contient(courante) {
            guard let parent = courante.parent else { return .compte }
            courante = parent
        }
        return courante
    }
}

// MARK: - Les branches, telles que la barre latérale les range

extension ArbreLateral {
    /// Les appareils sous « Appareils » : les vivants, et les révoqués si le
    /// réglage de la page les montre (`appareils.revoques.visibles`) — la
    /// barre latérale dit la même chose que la page.
    static func appareils(_ appareils: [Appareil], revoquesVisibles: Bool) -> [Appareil] {
        revoquesVisibles ? appareils : appareils.filter { !$0.estRevoque }
    }

    /// Les accès sous « Accès » : ceux qui tiennent — un accès révoqué reste
    /// barré dans la page, mais n'est plus une chose qu'on ouvre. Accordés
    /// par moi d'abord, puis reçus : l'ordre de la page.
    static func acces(_ autorisations: [Autorisation], moi: Identifiant?) -> [Autorisation] {
        let vivantes = autorisations.filter { !$0.estRevoquee }
        return vivantes.filter { $0.accordeePar == moi } + vivantes.filter { $0.accordeePar != moi }
    }

    /// Les paires sous « Annuaire local » : un titulaire par paire, sauf
    /// celles qu'on a retirées — les tuiles de la page, une à une.
    static func paires(_ locaux: [AnnuaireLocal]) -> [AnnuaireLocal] {
        locaux.filter { $0.estTitulaire && $0.etat != .retiree }
    }
}

// MARK: - Les adresses d'une machine

extension Machine {
    /// Les adresses IP sous lesquelles l'annuaire voit cette machine, IPv6
    /// d'abord, sans doublon.
    ///
    /// # D'où elles viennent — et d'où elles ne viennent pas
    ///
    /// Des **services vivants** que `GET /v1/machines/{m}/services` rend avec
    /// la liste des machines (``AnnuaireReel/machines()``) — aucune requête
    /// de plus : `vu_depuis`, l'adresse d'où l'annuaire a vu la connexion
    /// d'annonce, et les candidats que sa sonde a joints. Ce sont des
    /// adresses **observées** : derrière un NAT, c'est celle de la box.
    ///
    /// L'annuaire ne rend pas les `adresses_locales` que le daemon annonce
    /// (`protocole.md` §1.1) : elles ne sont pas ici, et une machine sans
    /// service vivant n'a pas d'adresse connue — l'écran le dit, il n'en
    /// invente pas.
    var adresses: [String] {
        var vues: [String] = []
        func ajouter(_ adresse: String) {
            guard !adresse.isEmpty, !vues.contains(where: { $0.caseInsensitiveCompare(adresse) == .orderedSame }) else { return }
            vues.append(adresse)
        }
        for service in services {
            guard case .annonce = service.etat else { continue }
            if let vu = service.diagnostic?.vuDepuis { ajouter(Self.adresseSansPort(vu)) }
            for candidat in service.candidats { ajouter(candidat.adresse) }
        }
        // Une adresse IPv6 porte des deux-points ; une IPv4, jamais.
        return vues.filter { $0.contains(":") } + vues.filter { !$0.contains(":") }
    }

    /// `[2001:db8::1]:51840` → `2001:db8::1` ; `203.0.113.4:61003` →
    /// `203.0.113.4`. Une adresse sans port reste telle quelle.
    static func adresseSansPort(_ texte: String) -> String {
        if texte.hasPrefix("["), let fin = texte.firstIndex(of: "]") {
            return String(texte[texte.index(after: texte.startIndex)..<fin])
        }
        // IPv4 : un seul deux-points, celui du port.
        if texte.filter({ $0 == ":" }).count == 1, let deuxPoints = texte.firstIndex(of: ":") {
            return String(texte[..<deuxPoints])
        }
        return texte
    }
}
