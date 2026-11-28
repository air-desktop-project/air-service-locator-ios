import AppKit
import SwiftUI

/// La fenêtre de l'application : une barre latérale, une vue détail.
///
/// La barre latérale est un arbre (``BarreLateraleVue``) : Compte, Machines
/// et chaque machine, Appareils et chaque appareil, Accès et chaque accès,
/// puis la fédération — et, dans la vue détail, tout ce que le widget n'a pas la place de dire : les
/// identifiants en entier, les dates, les verdicts, les gestes. Rien n'y est
/// tronqué ; c'est la raison d'être de cette fenêtre.
///
/// Tant qu'elle est ouverte, l'application est ordinaire — Dock, menu,
/// ⌘-Tab ; fermée, elle se retire dans la barre de menus. C'est ce que
/// `LSUIElement` seul ne sait pas faire, et ce que `onAppear`/`onDisappear`
/// font ici.
struct FenetreVue: View {
    static let identifiant = "principale"

    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(EtatFenetre.self) private var etat

    @Environment(MachineDeCeMac.self) private var machineDeCeMac: MachineDeCeMac?
    /// Les domaines, les paires et les inscriptions : lus pour l'arbre et
    /// leurs pages, une fois pour la fenêtre.
    @State private var lecture = LectureDeLaFederation()

    var body: some View {
        @Bindable var etat = etat
        Group {
            if session.premiereRelectureEnCours {
                ProgressView("Relecture du compte — Touch ID prouve la clé de ce Mac.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if session.compte == nil {
                SansCompteVue()
            } else {
                NavigationSplitView {
                    lateral
                } detail: {
                    page
                }
                .toolbar { barreDOutils }
                .environment(lecture)
                .onChange(of: arbre) { _, arbre in retenir(arbre) }
                .onAppear { retenir(arbre) }
                .sheet(item: $etat.feuille) { feuille in
                    FeuilleVue(feuille: feuille)
                        .environment(session)
                        .environment(donnees)
                        .environment(gestes)
                        .environment(machineDeCeMac)
                }
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .task { await donnees.recharger(session) }
        // La fédération suit chaque relecture et chaque relève.
        .task(id: donnees.reluA) {
            if session.compte != nil { await lecture.charger(session, donnees) }
        }
        .onAppear { NSApp.setActivationPolicy(.regular) }
        .onDisappear { NSApp.setActivationPolicy(.accessory) }
    }

    @Environment(GestesDuPanneau.self) private var gestes

    /// Ce Mac est-il déjà une machine que l'annuaire connaît ? Sinon, le
    /// geste est proposé — une machine oubliée là-bas se refait ici.
    private var ceMacEstUneMachine: Bool {
        guard let machineDeCeMac else { return true }
        return donnees.machines.contains { $0.id == machineDeCeMac.identifiant }
    }

    // MARK: - La barre d'outils

    /// Les pages de la fédération — domaines, paires, inscriptions, et
    /// chacun de leurs enfants — portent leurs propres gestes ; celles du
    /// compte, des machines, des appareils et des accès, ceux qui ajoutent
    /// une machine (``PageLaterale/estDeLaFederation``).
    private var pageDesMachines: Bool { !(etat.page ?? .compte).estDeLaFederation }

    @ToolbarContentBuilder private var barreDOutils: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if pageDesMachines {
                Button {
                    etat.feuille = .declarerMachine
                } label: {
                    Label("Ajouter une machine…", systemImage: "plus")
                }
                .help("Ajouter une machine — déclarer un Linux, et obtenir son code d'enrôlement")
                Button {
                    etat.feuille = .ceMacMachine
                } label: {
                    Label("Faire de ce Mac une machine…", systemImage: "laptopcomputer.and.arrow.down")
                }
                .help(ceMacEstUneMachine ? "Ce Mac est déjà une machine du compte" : "Faire de ce Mac une machine — déclarer et enrôler ce Mac, en un geste")
                .disabled(ceMacEstUneMachine)
            }
            Button {
                Task { await donnees.recharger(session) }
            } label: {
                Label("Relire l'annuaire", systemImage: "arrow.clockwise")
            }
            .help("Relire l'annuaire (⌘R)")
        }
    }

    // MARK: - La barre latérale

    /// La barre latérale (``BarreLateraleVue``), et à son pied l'annuaire et
    /// l'application, versions comprises.
    private var lateral: some View {
        BarreLateraleVue(arbre: arbre)
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(session.annuaire.nom)\(versionDeLAnnuaire)")
                    Text("\(Version.nomDeLApplication) \(Version.texte)")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
    }

    @AppStorage("appareils.revoques.visibles") private var revoquesVisibles = false

    /// L'arbre de la barre latérale, tiré de ce que la fenêtre sait. Une
    /// branche jamais lue vaut `nil` (``ArbreLateral``) : avant la première
    /// relecture, rien n'est encore « disparu ».
    private var arbre: ArbreLateral {
        var arbre = ArbreLateral()
        if donnees.reluA != nil {
            arbre.machines = donnees.machines.map(\.id)
            arbre.appareils = ArbreLateral.appareils(donnees.appareils, revoquesVisibles: revoquesVisibles).map(\.id)
            arbre.acces = ArbreLateral.acces(donnees.autorisations, moi: session.compte?.identifiant).map(\.id)
        }
        arbre.domaines = lecture.domaines?.map(\.id)
        for domaine in lecture.domaines ?? [] { arbre.machinesDesDomaines[domaine.id] = domaine.machines.map(\.id) }
        arbre.paires = lecture.locaux.map { ArbreLateral.paires($0).compactMap(\.membre) }
        arbre.inscriptions = lecture.inscriptions?.map(\.membre)
        if case .some(.some(let version)) = donnees.versionAnnuaire {
            arbre.federation = version.porteLesDomaines
            arbre.annuaireLocal = version.porteLesAnnuairesLocaux
        }
        arbre.administration = donnees.administreLesRacines
        return arbre
    }

    /// Une entrée dont l'objet a disparu — machine oubliée, appareil
    /// révoqué et masqué, domaine supprimé, inscription décidée — renvoie
    /// à son parent. Rien ne bouge tant que la première relecture n'a pas
    /// conclu : la version de l'annuaire, qui dit si la fédération existe,
    /// n'est pas encore connue.
    private func retenir(_ arbre: ArbreLateral) {
        guard donnees.reluA != nil else { return }
        let retenue = arbre.retenue(etat.page)
        if retenue != etat.page { etat.page = retenue }
    }

    private var versionDeLAnnuaire: String {
        switch donnees.versionAnnuaire {
        case .some(.some(let annuaire)): " · annuaire \(annuaire.version)"
        case .some(.none): " · version inconnue"
        case .none: ""
        }
    }

    // MARK: - La page

    @ViewBuilder private var page: some View {
        switch etat.page {
        case .compte, .none:
            CompteFenetreVue()
        case .machines:
            MachinesFenetreVue()
        case let .machine(id):
            if let machine = donnees.machine(id) {
                MachineFenetreVue(machine: machine)
            } else {
                ContentUnavailableView("Cette machine n'est plus dans l'annuaire", systemImage: "desktopcomputer")
            }
        case .appareils:
            AppareilsFenetreVue()
        case let .appareil(id):
            if let appareil = donnees.appareils.first(where: { $0.id == id }) {
                AppareilFenetreVue(appareil: appareil)
            } else {
                ContentUnavailableView("Cet appareil n'est plus dans l'annuaire", systemImage: "iphone.gen3")
            }
        case .acces:
            AccesFenetreVue()
        case let .unAcces(id):
            if let autorisation = donnees.autorisations.first(where: { $0.id == id }) {
                UnAccesFenetreVue(autorisation: autorisation)
            } else {
                ContentUnavailableView("Cet accès n'est plus dans l'annuaire", systemImage: "key.horizontal")
            }
        // La fédération a ses pages à elle sur le Mac, en tuiles ; le
        // détail d'un domaine, d'une paire, d'une inscription est une entrée
        // de la barre latérale, sous la sienne.
        case .domaines:
            DomainesFenetreVue()
        case let .domaine(id):
            DomaineFenetreVue(id: id, lecture: lecture)
        // Une machine à moi ouvre sa page, la même que sous « Machines » ;
        // celle d'un autre compte, ce que le domaine en montre.
        case let .machineDuDomaine(d, m):
            if let machine = donnees.machine(m) {
                MachineFenetreVue(machine: machine)
            } else {
                MachineRangeeFenetreVue(domaine: d, machine: m, lecture: lecture)
            }
        case .annuaireLocal:
            AnnuaireLocalFenetreVue()
        case let .paire(n):
            AnnuaireLocalFenetreVue(seule: n)
        case .administration:
            AdministrationFenetreVue()
        case let .inscription(membre):
            AdministrationFenetreVue(seule: membre)
        }
    }
}

/// Un geste en feuille : déclarer une machine, ou faire de ce Mac une
/// machine. La feuille est la même vue que le panneau montrait ; elle a ici
/// un titre, une marge et un bouton pour la fermer.
struct FeuilleVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(MachineDeCeMac.self) private var machineDeCeMac: MachineDeCeMac?
    @Environment(\.dismiss) private var fermer
    let feuille: EtatFenetre.Feuille

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(titre).font(.title2.weight(.semibold))
            switch feuille {
            case .declarerMachine:
                DeclarerVueMac { await donnees.recharger(session); fermer() }
            case .ceMacMachine:
                if let machineDeCeMac {
                    CeMacMachineVueMac(machineDeCeMac: machineDeCeMac) { await donnees.recharger(session); fermer() }
                } else {
                    Text("Le banc de démonstration ne sait pas enrôler une machine.").foregroundStyle(.secondary)
                }
            }
            HStack { Spacer(); Button("Fermer") { fermer() }.keyboardShortcut(.cancelAction) }
        }
        .padding(24)
        .frame(width: 520)
    }

    private var titre: String {
        switch feuille {
        case .declarerMachine: "Ajouter une machine"
        case .ceMacMachine: "Faire de ce Mac une machine"
        }
    }
}

/// Ce Mac n'a pas de compte : en ouvrir un, ou en rejoindre un — le geste
/// d'ouverture de compte, sous Touch ID.
struct SansCompteVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(GestesDuPanneau.self) private var gestes
    @State private var erreur: String?
    @State private var enCours = false
    /// Ce que `GET /v1/version` a dit : `nil` tant qu'on n'a pas demandé. Ce
    /// Mac n'a pas de compte, donc `Donnees` n'a rien relu — c'est cet écran
    /// qui demande, et lui seul.
    @State private var annuaire: VersionAnnuaire??
    @State private var codeSaisi = ""

    private var exigeUneInvitation: Bool { (annuaire ?? nil)?.exigeUneInvitation ?? false }
    private var invitation: CodeInvitation? { CodeInvitation.essai(codeSaisi) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            Text(Version.nomDeLApplication).font(.largeTitle.weight(.bold))
            Text("Vos machines, leurs daemons, et le port où les joindre.").font(.title3).foregroundStyle(.secondary)
            Text("Un compte est un jeu d'appareils, sans mot de passe. La clé de ce Mac vit dans sa Secure Enclave et signe sous Touch ID ; rien d'autre ne quitte la machine.")
                .font(.callout).foregroundStyle(.secondary)
            if exigeUneInvitation {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TextesInvitation.titre).font(.headline)
                    Text(TextesInvitation.explication).font(.callout).foregroundStyle(.secondary)
                    TextField(TextesInvitation.exemple, text: $codeSaisi)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: 220)
                    Text(TextesInvitation.duree).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let erreur = erreur ?? session.erreurDeRelecture { Text(erreur).font(.callout).foregroundStyle(Couleurs.Texte.alerte) }
            HStack {
                Button {
                    Task { await ouvrir() }
                } label: {
                    Label("Ouvrir un compte avec Touch ID", systemImage: "touchid")
                }
                .buttonStyle(.borderedProminent)
                .disabled(enCours || (exigeUneInvitation && invitation == nil))
                if enCours { ProgressView().controlSize(.small) }
            }
            Depliant("Rejoindre un compte existant", ouvert: Binding(get: { gestes.enCours == .rejoindre }, set: { gestes.enCours = $0 ? .rejoindre : nil })) {
                RejoindreVueMac()
            }
        }
        .frame(maxWidth: 520)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { annuaire = .some(try? await session.annuaire.version()) }
    }

    private func ouvrir() async {
        enCours = true
        defer { enCours = false }
        do {
            try await session.ouvrirCompte(invitation: exigeUneInvitation ? invitation : nil)
            erreur = nil
            await donnees.recharger(session)
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

/// Une marque de la barre latérale — « 1 nouveau », le nombre de demandes
/// en attente. **Pleine, texte blanc** : une capsule pâle au texte bleu
/// disparaissait dans le bleu d'une ligne sélectionnée ; celle-ci se lit
/// sur les deux fonds.
/// Le compteur d'une entrée de la barre latérale — machines, appareils,
/// accès. **Une pastille bleue à chiffres blancs**, et non un nombre gris
/// perdu au bout de la ligne : on le lit d'un coup d'œil, sur une ligne
/// sélectionnée comme sur les autres.
///
/// **Les trois ont la même largeur**, tenue pour trois chiffres : sans cela
/// « 5 » et « 128 » donnent deux pastilles de tailles différentes, et leurs
/// bords gauches dansent d'une ligne à l'autre.
struct PastilleCompteur: View {
    let nombre: Int

    var body: some View {
        Text("\(nombre)")
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.vertical, 1)
            .frame(minWidth: Self.largeur)
            .background(Couleurs.accent, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 0.5))
            .fixedSize()
    }

    /// De quoi écrire trois chiffres, marges comprises.
    static let largeur: CGFloat = 34
}

struct CompteurLateral: View {
    let texte: String

    var body: some View {
        Text(texte)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 7).padding(.vertical, 1)
            .background(Couleurs.accent, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 0.5))
            .foregroundStyle(.white)
            .fixedSize()
    }
}
