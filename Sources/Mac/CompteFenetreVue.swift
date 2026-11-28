import AppKit
import SwiftUI

/// Le compte : l'identifiant en entier, l'alias, l'annuaire — et les
/// appareils, parce que c'est l'écran qu'on regarde pour vérifier qu'aucun
/// appareil de trop n'est entré.
struct CompteFenetreVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(MachineDeCeMac.self) private var machineDeCeMac: MachineDeCeMac?
    @State private var editeAlias = false
    @State private var alias = ""
    @State private var erreur: String?
    @State private var enCours = false
    @State private var confirmeEffacement = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let erreur { Text(erreur).font(.callout).foregroundStyle(Couleurs.Texte.alerte) }
                if let compte = session.compte {
                    Carte(marges: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            LigneAGeste("Identifiant public") { TexteFixe(compte.identifiant.texte) } geste: { BoutonCopier(compte.identifiant.texte) }
                            Divider()
                            LigneAGeste("Alias public") {
                                if let alias = compte.alias {
                                    Text(alias).textSelection(.enabled)
                                } else {
                                    Text("aucun — sans alias, seul l'identifiant vous rend trouvable").foregroundStyle(.secondary)
                                }
                            } geste: {
                                Button(compte.alias == nil ? "Choisir…" : "Modifier…") { alias = compte.alias ?? ""; editeAlias = true }
                            }
                            Divider()
                            LigneAGeste("Annuaire") {
                                Text("\(session.annuaire.nom)\(versionDeLAnnuaire) — racines air-desktop-project")
                            }
                        }
                    }
                }
                AppareilsSection()
                NotificationsSection()
                // Le dernier acte d'une clé (`modele.md` §2.1) : tout en bas,
                // derrière une confirmation qui dit ce qui part. Sur le Mac,
                // l'identité de machine part avec — sa clé est révoquée.
                PiedDestructif(explication: "Tout part : vos appareils, vos machines et leurs services, vos accès donnés et reçus, votre alias — et l'identité de machine de ce Mac. Rien ne revient. Un compte dont le dernier appareil est révoqué s'efface de lui-même à trente jours.",
                               titre: "Effacer mon compte…") { confirmeEffacement = true }
                    .disabled(enCours)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Compte")
        .sheet(isPresented: $editeAlias) {
            FeuilleDeSaisie(titre: "Alias public du compte", explication: TextesNoms.regleAliasDeCompte, action: "Enregistrer",
                            actionPermise: (alias.isEmpty || NomsEtAlias.aliasDeCompteValide(alias)) && alias != (session.compte?.alias ?? ""),
                            enCours: enCours, erreur: erreur) {
                LigneAGeste("Alias") { TextField("alias", text: $alias).textFieldStyle(.roundedBorder) }
            } gauche: {
                if session.compte?.alias != nil {
                    BoutonDestructif("Retirer l'alias") { Task { await definirAlias(nil) } }
                }
            } valider: {
                Task { await definirAlias(alias.isEmpty ? nil : alias) }
            }
        }
        .confirmationDialog("Effacer ce compte ?", isPresented: $confirmeEffacement, titleVisibility: .visible) {
            Button("Effacer mon compte", role: .destructive) { Task { await effacer() } }
        } message: {
            Text("Vos appareils, vos machines et leurs services, vos accès donnés et reçus, votre alias, l'identité de machine de ce Mac — tout part, et rien ne revient.")
        }
    }

    private func effacer() async {
        enCours = true
        defer { enCours = false }
        do {
            let machine = machineDeCeMac
            try await session.effacerCompte { try machine?.oublier() }
            erreur = nil
            await donnees.recharger(session)
        } catch {
            erreur = error.messageAnnuaire
        }
    }

    private var versionDeLAnnuaire: String {
        switch donnees.versionAnnuaire {
        case .some(.some(let annuaire)): " — version \(annuaire.version)"
        case .some(.none): " — version inconnue"
        case .none: ""
        }
    }

    private func definirAlias(_ alias: String?) async {
        enCours = true
        defer { enCours = false }
        do {
            try await session.definirAlias(alias)
            editeAlias = false
            erreur = nil
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

/// La page Appareils : la même liste que sous le compte, seule.
struct AppareilsFenetreVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees

    var body: some View {
        ScrollView {
            AppareilsSection()
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Appareils")
    }
}

/// Les appareils du compte, chacun avec son `a-…` en entier : c'est lui qui
/// identifie, l'étiquette (modèle, plate-forme) ne fait que reconnaître.
struct AppareilsSection: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(GestesDuPanneau.self) private var gestes
    @Environment(MachineDeCeMac.self) private var machineDeCeMac: MachineDeCeMac?
    @State private var aRevoquer: Appareil?
    @State private var erreur: String?
    /// Les révoqués ne s'affichent pas par défaut : ils restent dans
    /// l'annuaire, marqués, mais une liste qui les mêle aux vivants dit mal
    /// combien d'appareils tiennent le compte. Le réglage est retenu.
    @AppStorage("appareils.revoques.visibles") private var revoquesVisibles = false

    /// Ce qu'on montre : tous, ou les vivants seulement — la règle de la
    /// barre latérale aussi (``ArbreLateral/appareils(_:revoquesVisibles:)``).
    private var appareilsMontres: [Appareil] {
        ArbreLateral.appareils(donnees.appareils, revoquesVisibles: revoquesVisibles)
    }

    private var nombreDeRevoques: Int { donnees.appareils.filter(\.estRevoque).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Titre("Appareils")
                Spacer()
                if nombreDeRevoques > 0 {
                    Toggle(isOn: $revoquesVisibles) {
                        Text("Voir les révoqués (\(nombreDeRevoques))")
                    }
                    .toggleStyle(.switch).controlSize(.small)
                }
                Button {
                    gestes.enCours = gestes.enCours == .enrolerAppareil ? nil : .enrolerAppareil
                } label: {
                    Label("Enrôler un autre appareil", systemImage: "plus")
                }
                .controlSize(.small)
            }
            if gestes.enCours == .enrolerAppareil {
                Carte(fond: Color(nsColor: .controlBackgroundColor)) {
                    EnrolerAppareilVueMac { await donnees.recharger(session) }
                }
            }
            if let erreur { Text(erreur).font(.callout).foregroundStyle(Couleurs.Texte.alerte) }
            Carte(marges: 0) {
                ForEach(Array(appareilsMontres.enumerated()), id: \.element.id) { indice, appareil in
                    if indice > 0 { Divider() }
                    ligne(appareil)
                }
                if appareilsMontres.isEmpty {
                    Text("Aucun appareil.").foregroundStyle(.secondary).padding(12)
                }
            }
            Text("L'annuaire ne connaît de chaque appareil que son identifiant : c'est lui qui dit si un appareil est bien l'un des vôtres. Un appareil que vous ne reconnaissez pas se révoque ; il reste dans l'annuaire, marqué, et « Voir les révoqués » le montre. Un appareil ne peut pas se révoquer lui-même.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .confirmationDialog("Révoquer \(aRevoquer?.titre ?? "cet appareil") ?", isPresented: Binding(get: { aRevoquer != nil }, set: { if !$0 { aRevoquer = nil } }), titleVisibility: .visible) {
            Button("Révoquer", role: .destructive) { if let aRevoquer { Task { await revoquer(aRevoquer) } } }
        } message: {
            Text("Cet appareil ne pourra plus administrer le compte. Il reste dans la liste, marqué.")
        }
    }

    private func ligne(_ appareil: Appareil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: appareil.icone).font(.title3)
                .foregroundStyle(appareil.estRevoque ? Color.secondary : Couleurs.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(appareil.titreAffiche)
                        .font(.body.weight(.medium))
                        .foregroundStyle(appareil.estRevoque ? .secondary : .primary)
                    if appareil.estCeluiCi { Text("cet appareil").font(.caption).foregroundStyle(.secondary) }
                    if appareil.estRevoque {
                        Text("révoqué").font(.caption.weight(.semibold))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(sousTitre(appareil)).font(.caption).foregroundStyle(.secondary)
                Copiable(appareil.id.texte)
            }
            Spacer()
            if !appareil.estRevoque && !appareil.estCeluiCi {
                BoutonDestructif("Révoquer…") { aRevoquer = appareil }.controlSize(.small)
            }
        }
        .padding(12)
    }

    private func sousTitre(_ appareil: Appareil) -> String {
        if appareil.estRevoque { return appareil.revoqueLe.map { "révoqué le \($0.jour)" } ?? "révoqué" }
        var morceaux = [appareil.enroleLe.map { "enrôlé le \($0.jour)" } ?? "enrôlé"]
        if appareil.estCeluiCi { morceaux.append("Touch ID") }
        if let attestation = appareil.attestation { morceaux.append(attestation.libelle) }
        if let plateforme = appareil.description?.plateforme { morceaux.append(plateforme.libelle) }
        if appareil.estCeluiCi, let machine = donnees.machine(machineDeCeMac?.identifiant ?? appareil.id) {
            morceaux.append("aussi la machine « \(machine.titre) »")
        }
        return morceaux.joined(separator: " · ")
    }

    private func revoquer(_ appareil: Appareil) async {
        do {
            try await session.annuaire.revoquerAppareil(appareil.id)
            erreur = nil
            await donnees.recharger(session)
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

extension Appareil {
    /// L'icône de sa plate-forme ; cet appareil est le Mac qui l'affiche.
    var icone: String {
        switch estCeluiCi ? .macos : description?.plateforme {
        case .macos: "laptopcomputer"
        case .android: "candybarphone"
        case .ios, nil: "iphone.gen3"
        }
    }

    /// Le titre à l'écran : pour cet appareil, le nom de ce Mac.
    @MainActor var titreAffiche: String { estCeluiCi ? (Host.current().localizedName ?? titre) : titre }
}

/// Un appareil, seul : ce que la page Appareils dit de lui sur une ligne,
/// mis en regard — l'entrée d'un appareil dans la barre latérale. Le même
/// geste : révoquer, sauf cet appareil-ci, qui ne peut pas se révoquer
/// lui-même.
struct AppareilFenetreVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(MachineDeCeMac.self) private var machineDeCeMac: MachineDeCeMac?
    let appareil: Appareil
    @State private var confirmeRevocation = false
    @State private var erreur: String?

    var body: some View {
        PageFenetre {
            HStack(spacing: 12) {
                Image(systemName: appareil.icone).font(.largeTitle)
                    .foregroundStyle(appareil.estRevoque ? Color.secondary : Couleurs.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(appareil.titreAffiche).font(.title2.weight(.semibold))
                    if appareil.estCeluiCi { Text("cet appareil").foregroundStyle(.secondary) }
                }
                if appareil.estRevoque { Badge("Révoqué", couleur: .secondary) }
            }
            if let erreur { Text(erreur).font(.callout).foregroundStyle(Couleurs.Texte.alerte) }
            Carte(marges: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    LigneAGeste("Identifiant") { TexteFixe(appareil.id.texte) } geste: { BoutonCopier(appareil.id.texte) }
                    Divider()
                    LigneAGeste("Modèle") {
                        if let modele = appareil.description?.modele { Text(modele).textSelection(.enabled) } else { Text("non dit — l'appareil ne l'a pas posé").foregroundStyle(.secondary) }
                    }
                    Divider()
                    LigneAGeste("Plate-forme") {
                        if let plateforme = appareil.description?.plateforme { Text(plateforme.libelle) } else { Text("non dite").foregroundStyle(.secondary) }
                    }
                    Divider()
                    LigneAGeste("Attestation") {
                        if let attestation = appareil.attestation { Text(attestation.libelle) } else { Text("inconnue").foregroundStyle(.secondary) }
                    }
                    Divider()
                    LigneAGeste("Enrôlé") {
                        // L'annuaire ne range pas de date : seul l'appareil
                        // qui a enrôlé la connaît.
                        if let le = appareil.enroleLe { Text("le \(le.jour)") } else { Text("date inconnue — l'annuaire n'en range pas").foregroundStyle(.secondary) }
                    }
                    Divider()
                    LigneAGeste("État") {
                        if appareil.estRevoque {
                            Text(appareil.revoqueLe.map { "révoqué le \($0.jour)" } ?? "révoqué")
                        } else {
                            Text(appareil.estCeluiCi ? "tient le compte — sa clé signe sous Touch ID" : "tient le compte")
                        }
                    }
                    if appareil.estCeluiCi, let machine = donnees.machine(machineDeCeMac?.identifiant ?? appareil.id) {
                        Divider()
                        LigneAGeste("Aussi la machine") { Text(machine.titre) }
                    }
                }
            }
            Text("L'annuaire ne connaît de chaque appareil que son identifiant : c'est lui qui dit si un appareil est bien l'un des vôtres. Le modèle et la plate-forme sont ce que l'appareil dit de lui-même — de quoi le reconnaître, pas de quoi le prouver.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if appareil.estCeluiCi {
                Text("Un appareil ne peut pas se révoquer lui-même : révoquez-le depuis un autre appareil du compte.")
                    .font(.callout).foregroundStyle(.secondary)
            } else if !appareil.estRevoque {
                PiedDestructif(explication: "Cet appareil ne pourra plus administrer le compte. Il reste dans la liste, marqué.",
                               titre: "Révoquer cet appareil…") { confirmeRevocation = true }
            }
        }
        .navigationTitle(appareil.titreAffiche)
        .confirmationDialog("Révoquer \(appareil.titre) ?", isPresented: $confirmeRevocation, titleVisibility: .visible) {
            Button("Révoquer", role: .destructive) { Task { await revoquer() } }
        } message: {
            Text("Cet appareil ne pourra plus administrer le compte. Il reste dans la liste, marqué.")
        }
    }

    private func revoquer() async {
        do {
            try await session.annuaire.revoquerAppareil(appareil.id)
            erreur = nil
            await donnees.recharger(session)
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

/// Les notifications de ce Mac : ce qu'elles sont, et le geste qui les
/// active — le seul endroit où la permission se demande
/// (``NotificationsMac``).
struct NotificationsSection: View {
    @Environment(Donnees.self) private var donnees

    private var notifications: NotificationsMac { donnees.notifications }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Titre("Notifications")
            Carte {
                HStack(spacing: 12) {
                    switch notifications.etat {
                    case .inconnu:
                        ProgressView().controlSize(.small)
                    case .aDemander:
                        Button("Activer") { Task { await notifications.activer() } }
                        Text("Désactivées").foregroundStyle(.secondary)
                    case .enAttente:
                        Label("En attente de votre réponse", systemImage: "hourglass").foregroundStyle(Couleurs.Texte.attention)
                        Text("— macOS affiche une demande en haut à droite de l'écran").foregroundStyle(.secondary)
                    case .autorisees:
                        Label("Activées", systemImage: "bell.badge").foregroundStyle(Couleurs.accent)
                    case .refusees:
                        Label("Refusées", systemImage: "bell.slash").foregroundStyle(.secondary)
                        Text("— se réactivent dans Réglages Système › Notifications").foregroundStyle(.secondary)
                    }
                }
            }
            Text(TextesNouveautes.explication).font(.caption).foregroundStyle(.secondary)
        }
        .task { await notifications.relireEtat() }
        // Un « Autoriser » cliqué dans la bannière, ou un réglage changé dans
        // Réglages Système, se voit au retour dans l'application — sans la
        // relancer.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifications.relireEtat() }
        }
    }
}
