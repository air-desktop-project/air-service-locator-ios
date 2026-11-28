import SwiftUI

// Mon annuaire local et l'administration des racines, sur le Mac : une
// tuile par annuaire, une tuile par demande. Ce que l'annuaire fixe se lit ;
// ce qui se change a son bouton en regard, et se saisit dans une feuille.

extension AnnuaireLocal.Etat {
    /// « Acceptée », « En attente »… : l'état en badge, avec sa couleur.
    @MainActor var badge: Badge {
        let texte = TextesDomaines.etat(self)
        let libelle = texte.prefix(1).uppercased() + texte.dropFirst()
        switch self {
        case .acceptee: return Badge(libelle, couleur: Couleurs.joignable, encre: Couleurs.Texte.joignable)
        case .attendue, .enAttente: return Badge(libelle, couleur: Couleurs.attention, encre: Couleurs.Texte.attention)
        case .refusee: return Badge(libelle, couleur: Couleurs.alerte, encre: Couleurs.Texte.alerte)
        case .retiree, .inconnu: return Badge(libelle, couleur: .secondary)
        }
    }
}

// MARK: - Mon annuaire local

extension EtatDeLAnnuaire {
    /// Vivant, parti, pas de nouvelles : en badge, avec sa couleur.
    @MainActor var badge: Badge {
        switch self {
        case .vivant: Badge(TextesDomaines.vivant, couleur: Couleurs.joignable, encre: Couleurs.Texte.joignable)
        case .parti: Badge(TextesDomaines.parti, couleur: Couleurs.attention, encre: Couleurs.Texte.attention)
        case .pasDeNouvelles: Badge(TextesDomaines.pasDeNouvelles, couleur: .secondary)
        }
    }
}

/// « Voie ouverte », « Voie tombée », ou « — » : la voie d'un membre vers
/// la racine qui répond.
struct EtiquetteDeVoie: View {
    let voie: AnnuaireLocal.Voie?

    var body: some View {
        HStack(spacing: 4) {
            switch voie {
            case .ouverte: PastilleMac(couleur: Couleurs.joignable)
            case .tombee: PastilleMac(couleur: Couleurs.attention)
            default: EmptyView()
            }
            Text(TextesDomaines.voie(voie)).foregroundStyle(couleur)
        }
        .font(.callout)
        .fixedSize()
    }

    /// Ouverte en vert, tombée en orange, inconnue en gris — la teinte
    /// lisible, puisque c'est un mot et non la pastille.
    private var couleur: Color {
        switch voie {
        case .ouverte: Couleurs.Texte.joignable
        case .tombee: Couleurs.Texte.attention
        default: .secondary
        }
    }
}

/// Où un membre se joint maintenant : ses locateurs publiés, un par ligne,
/// la voie en regard ; sans locateur, l'adresse déclarée — et on le dit.
///
/// **LA RÈGLE DES RACINES, PAS UNE AUTRE** (décision 81) : c'est ce que
/// rend `asl where <n-…> asl-directory`, lu ici dans `GET /v1/annuaires`
/// que la relève relit déjà — aucune requête de plus, aucun Touch ID.
struct AdressesDuMembre: View {
    let membre: AnnuaireLocal

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(membre.ouLeJoindre.enumerated()), id: \.offset) { rang, adresse in
                HStack(spacing: 10) {
                    TexteFixe(adresse)
                    if rang == 0 { EtiquetteDeVoie(voie: membre.voie) }
                }
            }
            if membre.locateurs.isEmpty {
                Text(TextesDomaines.aucuneAdressePubliee).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// L'adresse déclarée à l'inscription, et ce qu'il en reste : en retrait
/// quand elle ne sert plus, avec la mention qui dit pourquoi.
struct AdresseDeclaree: View {
    let membre: AnnuaireLocal

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TexteFixe(membre.adresse, secondaire: !membre.adresseDeclareeSert)
            // Sans locateur, « elle sert » se dit déjà sous « Se joint à ».
            if membre.etat == .acceptee, !membre.locateurs.isEmpty {
                // En gris, et non en alerte : ce n'est pas une panne, c'est
                // le membre qui fait ce qu'on attend de lui.
                Text(TextesDomaines.adresseDeclareeDite(membre)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Les feuilles de l'annuaire local.
enum FeuilleAnnuaire: Identifiable {
    /// Déclarer un annuaire (`nil`) ou le second membre d'un titulaire.
    case declarer(titulaire: Identifiant?)
    case confier(annuaire: Identifiant)

    var id: String {
        switch self {
        case let .declarer(titulaire): "declarer-\(titulaire?.texte ?? "")"
        case let .confier(n): "confier-\(n.texte)"
        }
    }
}

/// L'annuaire local : toutes ses paires, ou une seule — l'entrée d'une
/// paire dans la barre latérale (`seule`, son titulaire), avec les mêmes
/// gestes.
struct AnnuaireLocalFenetreVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(LectureDeLaFederation.self) private var lecture
    var seule: Identifiant? = nil
    @State private var feuille: FeuilleAnnuaire?
    @State private var aRetirer: Identifiant?
    @State private var secondARetirer: (membre: Identifiant, annuaire: Identifiant)?
    @State private var erreur: String?

    private var locaux: [AnnuaireLocal] { lecture.listeDesLocaux }
    private var domaines: [Domaine] { lecture.listeDesDomaines }
    private var charge: Bool { lecture.locaux != nil }

    /// Les titulaires, sauf ceux qu'on a retirés : une paire retirée ne se
    /// gère plus. La règle est celle de l'arbre (``ArbreLateral/paires(_:)``).
    private var titulaires: [AnnuaireLocal] {
        ArbreLateral.paires(locaux).filter { seule == nil || $0.membre == seule }
    }
    /// Les déclarations dont la machine n'a pas encore présenté le code —
    /// sur la page de l'annuaire local seulement, pas sur celle d'une paire.
    private var declarations: [AnnuaireLocal] {
        seule != nil ? [] : locaux.filter { $0.membre == nil && $0.annuaire == nil && $0.etat == .attendue }
    }

    var body: some View {
        PageFenetre(introduction: seule == nil ? "Une machine de votre compte qui sert elle-même vos domaines, inscrite auprès des racines. Une paire tient au plus deux membres : le titulaire et son secours." : nil) {
            if let erreur = erreur ?? lecture.erreurLocaux { Text(erreur).foregroundStyle(Couleurs.Texte.alerte) }
            if seule != nil, charge, titulaires.isEmpty {
                ContentUnavailableView("Cette paire n'est plus dans l'annuaire", systemImage: "server.rack")
            } else if charge && titulaires.isEmpty && declarations.isEmpty {
                ContentUnavailableView("Aucun annuaire local", systemImage: "server.rack",
                                       description: Text("Déclarez-en un avec « Déclarer un annuaire local… » : l'application donne le code que la machine présentera aux racines."))
            }
            ForEach(titulaires) { titulaire in tuile(titulaire) }
            ForEach(declarations) { declaration in
                Tuile {
                    HStack {
                        Text("Déclaration en attente de présentation").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                        declaration.etat.badge
                    }
                    LigneAGeste("Adresse") { TexteFixe(declaration.adresse) } geste: { BoutonCopier(declaration.adresse) }
                    if let expire = declaration.expireLe {
                        LigneAGeste("Code") { Text("expire \(expire.relatif)") }
                    }
                    Text("La machine n'a pas encore présenté son code. Un code perdu se remplace par une nouvelle déclaration.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(seule.map { "\(TextesDomaines.annuaireLocal) — \($0.abrege)" } ?? TextesDomaines.annuaireLocal)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if seule == nil {
                    Button { feuille = .declarer(titulaire: nil) } label: { Label("Déclarer un annuaire local…", systemImage: "plus") }
                        .labelStyle(.titleAndIcon)
                        .help("Déclarer un annuaire local — obtenir le code que la machine présentera")
                }
            }
        }
        .sheet(item: $feuille) { feuille in
            FeuilleAnnuaireVue(feuille: feuille, domaines: domaines) { await charger() }
                .environment(session).environment(donnees)
        }
        .confirmationDialog(TextesDomaines.retirer, isPresented: Binding(get: { aRetirer != nil }, set: { if !$0 { aRetirer = nil } }), titleVisibility: .visible) {
            Button(TextesDomaines.retirer, role: .destructive) {
                if let aRetirer { Task { await faire { try await session.annuaire.retirerAnnuaire(aRetirer) } } }
            }
        } message: {
            Text(TextesDomaines.confirmerRetrait)
        }
        .confirmationDialog("Retirer le second membre ?", isPresented: Binding(get: { secondARetirer != nil }, set: { if !$0 { secondARetirer = nil } }), titleVisibility: .visible) {
            Button("Retirer le second membre", role: .destructive) {
                if let second = secondARetirer { Task { await faire { try await session.annuaire.retirerMembre(second.membre, de: second.annuaire) } } }
            }
        } message: {
            Text("La paire reste, servie par son titulaire seul, sans secours.")
        }
    }

    @ViewBuilder private func tuile(_ titulaire: AnnuaireLocal) -> some View {
        let n = titulaire.annuaire ?? titulaire.membre
        let seconds = locaux.filter { $0.annuaire == n && $0.membre != n && $0.etat != .retiree }
        let servis = domaines.filter { n.map { .annuaire($0) } == $0.hebergePar }
        let membres = [titulaire] + seconds
        let etat = EtatDeLAnnuaire(membres: membres)
        let fautes = membres.compactMap(TextesDomaines.paireFautive)
        Tuile {
            HStack(spacing: 10) {
                Image(systemName: "server.rack").foregroundStyle(.secondary)
                Text("Titulaire de la paire").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                // L'annuaire, tel que la racine qui répond le voit ; puis
                // l'inscription du titulaire.
                if titulaire.etat == .acceptee { etat.badge }
                titulaire.etat.badge
            }
            if let membre = titulaire.membre {
                LigneAGeste("Identifiant") { TexteFixe(membre.texte) } geste: { BoutonCopier(membre.texte) }
            }
            // Où il se joint maintenant, d'abord ; l'adresse déclarée
            // ensuite, nommée comme telle — elle ment après un changement de
            // préfixe, ses locateurs non.
            if titulaire.etat == .acceptee {
                LigneAGeste(TextesDomaines.seJoint) {
                    AdressesDuMembre(membre: titulaire)
                } geste: { BoutonCopier(titulaire.ouLeJoindre.joined(separator: "\n")) }
            }
            LigneAGeste(TextesDomaines.adresseDeclaree) {
                AdresseDeclaree(membre: titulaire)
            } geste: { BoutonCopier(titulaire.adresse) }
            LigneAGeste("Second membre") {
                if seconds.isEmpty {
                    Text("aucun — la paire n'a pas de secours").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(seconds) { second in
                            HStack(spacing: 8) {
                                TexteFixe(second.membre?.texte ?? second.adresse)
                                second.etat.badge
                            }
                            if second.membre != nil {
                                if second.etat == .acceptee { AdressesDuMembre(membre: second) }
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text("\(TextesDomaines.adresseDeclaree) :").font(.caption).foregroundStyle(.secondary)
                                    AdresseDeclaree(membre: second)
                                }
                            }
                        }
                    }
                }
            } geste: {
                if let n, titulaire.etat == .acceptee {
                    if let second = seconds.first(where: { $0.membre != nil }), let membre = second.membre {
                        Button("Retirer…") { secondARetirer = (membre, n) }
                    } else if seconds.isEmpty {
                        Button("Déclarer…") { feuille = .declarer(titulaire: n) }
                    }
                }
            }
            // La paire : réglée, ou mal réglée — dit, avec quoi faire. Rien
            // pour un titulaire seul, ni tant que la racine n'en sait rien.
            if !fautes.isEmpty {
                LigneAGeste("Paire") {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(TextesDomaines.paireMalReglee, systemImage: "exclamationmark.triangle.fill").fontWeight(.semibold)
                        ForEach(fautes, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                    }
                    .foregroundStyle(Couleurs.Texte.alerte)
                }
            } else if membres.contains(where: { $0.paire == .reglee }) {
                LigneAGeste("Paire") {
                    Label(TextesDomaines.paireReglee, systemImage: "checkmark").font(.callout).foregroundStyle(.secondary)
                }
            }
            LigneAGeste("Domaines servis") {
                if servis.isEmpty {
                    Text("aucun").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 3) { ForEach(servis) { Text($0.titre) } }
                }
            } geste: {
                if let n, titulaire.etat == .acceptee { Button("Confier un domaine…") { feuille = .confier(annuaire: n) } }
            }
            Text(TextesDomaines.adressesAide)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let n {
                PiedDestructif(explication: TextesDomaines.confirmerRetrait, titre: "\(TextesDomaines.retirer)…") { aRetirer = n }
            }
        }
    }

    private func charger() async {
        await lecture.charger(session, donnees)
    }

    private func faire(_ geste: @MainActor () async throws -> Void) async {
        do {
            try await geste()
            erreur = nil
            await donnees.recharger(session)
            await charger()
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

/// Déclarer (un annuaire, ou le second membre) puis montrer le code et la
/// commande ; ou confier un domaine à cet annuaire.
private struct FeuilleAnnuaireVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(\.dismiss) private var fermer
    let feuille: FeuilleAnnuaire
    let domaines: [Domaine]
    let relire: @MainActor () async -> Void

    @State private var adresse = ""
    @State private var code: CodeInscription?
    @State private var domaine: Identifiant?
    @State private var enCours = false
    @State private var erreur: String?

    var body: some View {
        switch feuille {
        case let .declarer(titulaire):
            if let code {
                codeObtenu(code)
            } else {
                FeuilleDeSaisie(titre: titulaire == nil ? "Déclarer un annuaire local" : "Déclarer le second membre de la paire",
                                explication: titulaire == nil
                                    ? "L'application demande aux racines un code d'inscription, que la machine présentera avec sa clé d'identité."
                                    : "Le secours de la paire : une seconde machine, qui présentera ce code avec SA clé.",
                                action: "Déclarer", actionPermise: NomsEtAlias.adresseValide(adresse), enCours: enCours, erreur: erreur) {
                    VStack(alignment: .leading, spacing: 4) {
                        LigneAGeste(TextesDomaines.adresse) {
                            TextField("[2001:db8::1]:6630", text: $adresse).textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                        }
                        Text(TextesDomaines.adresseAide).font(.caption).foregroundStyle(.secondary).padding(.leading, 144)
                    }
                } valider: {
                    Task { await declarer(titulaire) }
                }
            }
        case let .confier(n):
            // Jamais le domaine racine : il ne se confie pas.
            let candidats = domaines.filter { $0.proprietaire == session.compte?.identifiant && !$0.estRacine && $0.hebergePar != .annuaire(n) }
            FeuilleDeSaisie(titre: "Confier un domaine à cet annuaire",
                            explication: "Il servira le domaine choisi à la place des racines ; le rendre aux racines se fait depuis le domaine.",
                            action: "Confier", actionPermise: domaine != nil, enCours: enCours, erreur: erreur) {
                if candidats.isEmpty {
                    Text("Tous vos domaines sont déjà servis par cet annuaire.").foregroundStyle(.secondary)
                } else {
                    Picker("Domaine", selection: $domaine) {
                        ForEach(candidats) { Text($0.titreComplet).tag(Identifiant?.some($0.id)) }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                }
            } valider: {
                guard let domaine else { return }
                Task {
                    enCours = true
                    defer { enCours = false }
                    do {
                        try await session.annuaire.confier(domaine: domaine, a: n)
                        await relire()
                        fermer()
                    } catch {
                        erreur = error.messageAnnuaire
                    }
                }
            }
        }
    }

    private func codeObtenu(_ code: CodeInscription) -> some View {
        let commande = TextesDomaines.commande(code: code.code, racine: session.annuaireChoisi?.pourLaLigneDeCommande ?? session.annuaire.nom)
        return VStack(alignment: .leading, spacing: 14) {
            Text(TextesDomaines.codeTitre).font(.title3.weight(.semibold))
            Carte(marges: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(code.code).font(.system(size: 26, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                        Spacer()
                        Text("expire \(code.expireLe.relatif)").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(commande).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        BoutonCopier(commande).controlSize(.small)
                    }
                    .padding(8)
                    .background(Color(nsColor: .underPageBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    Text(TextesDomaines.codeAide).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack { Spacer(); Button("Fermer") { fermer() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22)
        .frame(width: 560)
    }

    private func declarer(_ titulaire: Identifiant?) async {
        enCours = true
        defer { enCours = false }
        do {
            if let titulaire {
                code = try await session.annuaire.declarerSecondMembre(de: titulaire, adresse: adresse)
            } else {
                code = try await session.annuaire.declarerAnnuaire(adresse: adresse)
            }
            erreur = nil
            await relire()
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}

// MARK: - L'administration des racines

/// Les inscriptions en attente : toutes, ou une seule — l'entrée d'une
/// inscription dans la barre latérale (`seule`, son membre), avec les
/// mêmes gestes.
struct AdministrationFenetreVue: View {
    @Environment(Session.self) private var session
    @Environment(Donnees.self) private var donnees
    @Environment(LectureDeLaFederation.self) private var lecture
    var seule: Identifiant? = nil
    @State private var aDecider: (Inscription, Bool)?
    @State private var erreur: String?

    private var inscriptions: [Inscription] {
        (lecture.inscriptions ?? []).filter { seule == nil || $0.membre == seule }
    }
    private var charge: Bool { lecture.inscriptions != nil }

    var body: some View {
        Group {
            if seule != nil, charge, inscriptions.isEmpty {
                ContentUnavailableView("Cette inscription n'est plus en attente", systemImage: "checkmark.shield")
            } else if charge && inscriptions.isEmpty && (erreur ?? lecture.erreurInscriptions) == nil {
                ContentUnavailableView("Aucune inscription en attente", systemImage: "checkmark.shield",
                                       description: Text("Quand un annuaire local demande à être inscrit auprès des racines, sa demande apparaît ici pour être acceptée ou refusée."))
            } else {
                PageFenetre(introduction: "Les annuaires locaux qui demandent à être inscrits auprès des racines. Chaque décision demande confirmation.") {
                    if let erreur = erreur ?? lecture.erreurInscriptions { Text(erreur).foregroundStyle(Couleurs.Texte.alerte) }
                    ForEach(inscriptions) { tuile($0) }
                }
            }
        }
        .navigationTitle(seule.map { "\(TextesDomaines.administration) — \($0.abrege)" } ?? TextesDomaines.administration)
        .confirmationDialog(aDecider.map { $0.1 ? TextesDomaines.accepter : TextesDomaines.refuser } ?? "",
                            isPresented: Binding(get: { aDecider != nil }, set: { if !$0 { aDecider = nil } }),
                            titleVisibility: .visible) {
            if let (inscription, accepte) = aDecider {
                Button(accepte ? TextesDomaines.accepter : TextesDomaines.refuser, role: accepte ? nil : .destructive) {
                    Task { await decider(inscription, accepte) }
                }
            }
        } message: {
            if let (inscription, accepte) = aDecider {
                Text(accepte
                     ? TextesDomaines.confirmerAcceptation(membre: inscription.membre.texte, adresse: inscription.adresse, proprietaire: inscription.proprietaire.texte)
                     : TextesDomaines.confirmerRefus)
            }
        }
    }

    private func tuile(_ inscription: Inscription) -> some View {
        let titulaire = inscription.membre == inscription.annuaire
        return Tuile {
            HStack {
                Text(titulaire ? "Titulaire d'une nouvelle paire" : "Second membre d'une paire").font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                AnnuaireLocal.Etat.enAttente.badge
            }
            LigneAGeste("Membre") { TexteFixe(inscription.membre.texte) } geste: { BoutonCopier(inscription.membre.texte) }
            if !titulaire {
                LigneAGeste("Titulaire") { TexteFixe(inscription.annuaire.texte) } geste: { BoutonCopier(inscription.annuaire.texte) }
            }
            LigneAGeste("Adresse") { TexteFixe(inscription.adresse) } geste: { BoutonCopier(inscription.adresse) }
            LigneAGeste("Demandé par") { TexteFixe(inscription.proprietaire.texte) } geste: { BoutonCopier(inscription.proprietaire.texte) }
            Divider()
            HStack(spacing: 8) {
                Spacer()
                BoutonDestructif("\(TextesDomaines.refuser)…") { aDecider = (inscription, false) }
                Button("\(TextesDomaines.accepter)…") { aDecider = (inscription, true) }.buttonStyle(.borderedProminent)
            }
        }
    }

    private func decider(_ inscription: Inscription, _ accepte: Bool) async {
        do {
            try await session.annuaire.decider(inscription: inscription.membre, accepte: accepte)
            erreur = nil
            // Décidée, l'inscription quitte la liste — et la barre
            // latérale, qui renvoie sa page à « Administration ».
            await lecture.charger(session, donnees)
        } catch {
            erreur = error.messageAnnuaire
        }
    }
}
