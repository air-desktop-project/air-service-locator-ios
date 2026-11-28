import SwiftUI

/// La barre latérale de la fenêtre : un arbre.
///
/// # Chaque nœud est une entrée
///
/// « Machines » n'est plus un en-tête de section : c'est une entrée qu'on
/// sélectionne (toutes les machines, en tableau), et sous elle, chaque
/// machine. De même Appareils et chaque appareil, Accès et chaque accès,
/// puis, sous « Fédération », Domaines et chaque domaine, Annuaire local et
/// chaque paire, Administration et chaque inscription en attente. Sous
/// chaque domaine, un troisième rang : les machines qui y sont rangées
/// (0.36.0), les miennes comme celles d'autres comptes. Ce que
/// l'arbre contient, et où revient une sélection dont l'objet a disparu, se
/// décide dans ``ArbreLateral`` ; cette vue ne fait que le dessiner.
///
/// # Pourquoi `DisclosureGroup` dans des sections
///
/// Une liste à sélection qui mêle lignes nues et sections perd la sélection
/// des lignes qui suivent une section : tout reste donc en sections, comme
/// avant. Dans une section, une branche est un `DisclosureGroup` dont
/// l'étiquette porte le `tag` de sa page — un clic sur l'étiquette la
/// sélectionne, un clic sur le chevron la déplie. Vérifié sur macOS 15 : le
/// parent et ses enfants se sélectionnent, de part et d'autre de la section
/// « Fédération », et la sélection tient quand les listes sont remplacées
/// par une relecture (les `tag` sont des identifiants, pas des objets).
///
/// L'état déplié de chaque branche est retenu d'un lancement à l'autre
/// (`@AppStorage`) ; une page ouverte d'ailleurs — le widget sur une
/// machine, « Ouvrir » sur un domaine — déplie sa branche pour se montrer.
struct BarreLateraleVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(EtatFenetre.self) private var etat
    @Environment(LectureDeLaFederation.self) private var lecture
    let arbre: ArbreLateral

    @AppStorage("barreLaterale.deplie.machines") private var deplieMachines = true
    @AppStorage("barreLaterale.deplie.appareils") private var deplieAppareils = false
    @AppStorage("barreLaterale.deplie.acces") private var deplieAcces = false
    @AppStorage("barreLaterale.deplie.domaines") private var deplieDomaines = true
    @AppStorage("barreLaterale.deplie.annuaireLocal") private var deplieAnnuaireLocal = false
    @AppStorage("barreLaterale.deplie.administration") private var deplieAdministration = true
    /// Les domaines REPLIÉS, leurs identifiants séparés d'une espace : un
    /// domaine neuf arrive déplié, ses machines en vue.
    @AppStorage("barreLaterale.replies.domaines") private var domainesReplies = ""

    var body: some View {
        @Bindable var etat = etat
        List(selection: $etat.page) {
            Section {
                Label("Compte", systemImage: "person.crop.circle").tag(PageLaterale.compte)
            }
            Section {
                branche(.machines, deplie: $deplieMachines) {
                    HStack {
                        Label("Machines", systemImage: "desktopcomputer")
                        Spacer()
                        PastilleCompteur(nombre: donnees.machines.count)
                    }
                }
                branche(.appareils, deplie: $deplieAppareils) {
                    HStack {
                        Label("Appareils", systemImage: "iphone.gen3")
                        Spacer()
                        PastilleCompteur(nombre: donnees.appareilsVivants.count)
                    }
                }
                branche(.acces, deplie: $deplieAcces) {
                    HStack {
                        Label("Accès", systemImage: "key.horizontal")
                        Spacer()
                        // Les accès reçus jamais montrés — ce que la page « Accès »
                        // marquera « nouveau », et remettra à zéro en s'ouvrant.
                        if session.nouveautes > 0 {
                            CompteurLateral(texte: "\(session.nouveautes) \(TextesNouveautes.marque)")
                        }
                        PastilleCompteur(nombre: donnees.autorisations.filter { !$0.estRevoquee }.count)
                    }
                }
            }
            // Selon ce que la racine sert : domaines depuis 0.23.0, annuaire
            // local et administration depuis 0.27.0.
            if arbre.contient(.domaines) {
                Section("Fédération") {
                    branche(.domaines, deplie: $deplieDomaines) {
                        Label(TextesDomaines.domaines, systemImage: "square.stack.3d.up")
                    }
                    if arbre.contient(.annuaireLocal) {
                        branche(.annuaireLocal, deplie: $deplieAnnuaireLocal) {
                            Label(TextesDomaines.annuaireLocal, systemImage: "server.rack")
                        }
                    }
                    if arbre.contient(.administration) {
                        branche(.administration, deplie: $deplieAdministration) {
                            HStack {
                                Label(TextesDomaines.administration, systemImage: "checkmark.shield")
                                Spacer()
                                // Les demandes qui attendent une décision.
                                if donnees.inscriptionsEnAttente > 0 {
                                    CompteurLateral(texte: "\(donnees.inscriptionsEnAttente)")
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .onChange(of: etat.page, initial: true) { _, page in deplier(pour: page) }
    }

    /// Une branche : l'entrée, sélectionnable, et ses enfants dessous. Sans
    /// enfant, une ligne simple — un chevron qui ne déplierait rien
    /// mentirait.
    @ViewBuilder private func branche<Etiquette: View>(_ page: PageLaterale, deplie: Binding<Bool>,
                                                        @ViewBuilder etiquette: () -> Etiquette) -> some View {
        let enfants = arbre.enfants(de: page)
        if enfants.isEmpty {
            etiquette().tag(page)
        } else {
            DisclosureGroup(isExpanded: deplie) {
                ForEach(enfants, id: \.self) { enfant in
                    let petitsEnfants = arbre.enfants(de: enfant)
                    if petitsEnfants.isEmpty {
                        ligne(enfant).tag(enfant)
                    } else {
                        DisclosureGroup(isExpanded: deplieSousDomaines(enfant)) {
                            ForEach(petitsEnfants, id: \.self) { petit in
                                ligne(petit).tag(petit)
                            }
                        } label: {
                            ligne(enfant).tag(enfant)
                        }
                    }
                }
            } label: {
                etiquette().tag(page)
            }
        }
    }

    /// La ligne d'un enfant : de quoi le reconnaître d'un coup d'œil. Le
    /// détail entier est dans sa page.
    @ViewBuilder private func ligne(_ page: PageLaterale) -> some View {
        switch page {
        case let .machine(id):
            if let machine = donnees.machine(id) {
                HStack(spacing: 8) {
                    PastilleMac(couleur: machine.couleur)
                    Text(machine.titre)
                }
            }
        case let .appareil(id):
            if let appareil = donnees.appareils.first(where: { $0.id == id }) {
                Label(appareil.titreAffiche, systemImage: appareil.icone)
                    .foregroundStyle(appareil.estRevoque ? .secondary : .primary)
                    .help(appareil.estRevoque ? "Révoqué" : appareil.id.texte)
            }
        case let .unAcces(id):
            if let autorisation = donnees.autorisations.first(where: { $0.id == id }) {
                let accordee = autorisation.accordeePar == session.compte?.identifiant
                Label(accordee ? (autorisation.etiquette.isEmpty ? "Sans étiquette" : autorisation.etiquette)
                               : "De \(autorisation.accordeePar.abrege)",
                      systemImage: accordee ? "arrow.up.right" : "arrow.down.left")
                    .help(accordee ? "Accordé à \(autorisation.accordeeA.texte)" : "Accordé par \(autorisation.accordeePar.texte)")
            }
        case let .domaine(id):
            if let domaine = lecture.domaine(id) {
                Text(domaine.alias ?? domaine.id.abrege)
                    .help(domaine.id.texte)
            }
        case let .machineDuDomaine(d, m):
            if let rangee = lecture.domaine(d)?.machines.first(where: { $0.id == m }) {
                let aMoi = rangee.proprietaire == session.compte?.identifiant
                HStack(spacing: 8) {
                    PastilleMac(couleur: donnees.machine(m)?.couleur ?? Couleurs.parti)
                    Text(rangee.titre)
                        .foregroundStyle(aMoi ? .primary : .secondary)
                }
                .help(aMoi ? "\(m.texte) · à vous" : "\(m.texte) · \(rangee.proprietaire.texte)")
            }
        case let .paire(n):
            HStack(spacing: 8) {
                PastilleMac(couleur: couleur(de: n))
                Text(n.abrege).font(.system(.body, design: .monospaced))
            }
            .help(n.texte)
        case let .inscription(membre):
            Text(membre.abrege).font(.system(.body, design: .monospaced))
                .help(membre.texte)
        default:
            EmptyView()
        }
    }

    /// La puce d'une paire : vivante, partie, ou pas de nouvelles — ce que
    /// sa tuile dit en badge.
    private func couleur(de n: Identifiant) -> Color {
        let membres = lecture.listeDesLocaux.filter { $0.annuaire == n && $0.etat != .retiree }
        switch EtatDeLAnnuaire(membres: membres) {
        case .vivant: return Couleurs.joignable
        case .parti: return Couleurs.attention
        case .pasDeNouvelles: return Couleurs.parti
        }
    }

    /// L'état déplié d'un nœud du troisième rang — un domaine.
    private func deplieSousDomaines(_ page: PageLaterale) -> Binding<Bool> {
        guard case let .domaine(d) = page else { return .constant(true) }
        return Binding(
            get: { !domainesReplies.split(separator: " ").contains(Substring(d.texte)) },
            set: { ouvert in
                var replies = domainesReplies.split(separator: " ").map(String.init).filter { $0 != d.texte }
                if !ouvert { replies.append(d.texte) }
                domainesReplies = replies.joined(separator: " ")
            })
    }

    /// Une page ouverte sous une branche repliée déplie la branche : la
    /// sélection doit se voir.
    private func deplier(pour page: PageLaterale?) {
        if case let .machineDuDomaine(d, _) = page {
            deplieDomaines = true
            deplieSousDomaines(.domaine(d)).wrappedValue = true
            return
        }
        switch page?.parent {
        case .machines: deplieMachines = true
        case .appareils: deplieAppareils = true
        case .acces: deplieAcces = true
        case .domaines: deplieDomaines = true
        case .annuaireLocal: deplieAnnuaireLocal = true
        case .administration: deplieAdministration = true
        default: break
        }
    }
}
