import AppKit
import SwiftUI

/// Toutes les machines du compte, en tableau : ce que montre l'entrée
/// « Machines » de la barre latérale.
///
/// # Un tableau, pour que la colonne suivante soit une ligne
///
/// Un `Table` SwiftUI : chaque colonne est un `TableColumn`, triable par son
/// en-tête quand elle a une `value`. Ajouter l'état de la clé, c'est ajouter
/// une colonne ici — rien d'autre ne bouge.
///
/// **Les capacités en icônes** (0.34.0) : une antenne pour « annonce », une
/// loupe pour « lecture » (``Capacite/symbole``), toujours à la même place —
/// une capacité absente laisse son emplacement vide, pour qu'une colonne se
/// lise de haut en bas. Aucune capacité : un tiret barré. Le mot est dans
/// l'infobulle et pour VoiceOver. **Services** : le nombre de services que
/// l'annuaire connaît sur la machine, quel que soit leur état.
///
/// **L'écho** (0.35.0) : la pastille et le verdict en un mot court ; le
/// libellé entier, par où, quand et par qui, dans l'infobulle. Pas
/// d'``EtatDEchoVue`` ici : son détail porte le `.fixedSize` vertical qui,
/// sous un `Table`, fait cesser tout dessin de la fenêtre (voir la légende).
/// Le tri range du pire au meilleur : autre clé, injoignable, en cours,
/// pas d'écho, de l'intérieur, du dehors.
///
/// **Ouvrir une machine** : double-clic ou Retour sur sa ligne (l'action
/// première du tableau, comme dans le Finder), ou « Ouvrir » au clic droit.
/// Un clic simple ne fait que choisir la ligne : sur un Mac, c'est ce qu'on
/// attend d'un tableau, et c'est ce qui permet de copier un identifiant sans
/// changer de page. Chaque machine est aussi une entrée enfant de
/// « Machines » dans la barre latérale.
struct MachinesFenetreVue: View {
    @Environment(Donnees.self) private var donnees
    @Environment(EtatFenetre.self) private var etat
    @State private var choisies: Set<Identifiant> = []
    @State private var tri = [KeyPathComparator(\Machine.titre)]

    private var lignes: [Machine] { donnees.machines.sorted(using: tri) }

    var body: some View {
        Group {
            if donnees.machines.isEmpty {
                ContentUnavailableView("Aucune machine", systemImage: "desktopcomputer",
                                       description: Text("Déclarez-en une avec « Ajouter une machine… » : l'application donne le code que la machine présentera."))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    tableau
                    Text("Double-cliquez une machine pour ouvrir sa page. Les adresses IP sont celles sous lesquelles l'annuaire voit ses services annoncés — observées, donc celle de la box derrière un NAT ; une machine sans service annoncé n'en a aucune de connue.")
                        .font(.caption).foregroundStyle(.secondary)
                        // PAS DE `.fixedSize(horizontal: false, vertical: true)`
                        // ICI. Sous un `Table`, dans la vue détail d'un
                        // `NavigationSplitView`, il fait cesser tout dessin
                        // de la fenêtre — barre latérale comprise — sur
                        // macOS 15 (0.33.0, reproduit le 2026-11-28 dans un
                        // harnais minimal : sans lui, tout se dessine). La
                        // légende passe à la ligne d'elle-même.
                        .padding(.horizontal, 16).padding(.vertical, 10)
                }
            }
        }
        .navigationTitle("Machines")
    }

    private var tableau: some View {
        Table(lignes, selection: $choisies, sortOrder: $tri) {
            TableColumn("Identifiant", value: \.id.texte) { machine in
                TexteFixe(machine.id.texte)
            }
            .width(min: 250, ideal: 270)
            TableColumn("Nom", value: \.titre) { machine in
                HStack(spacing: 8) {
                    PastilleMac(couleur: machine.couleur)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(machine.titre)
                        if let sousTitre = machine.sousTitre {
                            Text(sousTitre).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .width(min: 140, ideal: 200)
            TableColumn("Capacités", value: \.rangDesCapacites) { machine in
                IconesDeCapacites(capacites: machine.capacites)
            }
            .width(min: 70, ideal: 80, max: 100)
            TableColumn("Services", value: \.services.count) { machine in
                Text(machine.services.count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(machine.services.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 60, ideal: 70, max: 90)
            TableColumn(TextesEcho.titre, value: \.rangDeLEcho) { machine in
                CelluleDEcho(echo: machine.echo)
            }
            .width(min: 110, ideal: 150)
            TableColumn("Adresses IP") { machine in
                let adresses = machine.adresses
                if adresses.isEmpty {
                    Text("aucune connue").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(adresses, id: \.self) { TexteFixe($0) }
                    }
                }
            }
            .width(min: 180, ideal: 280)
        }
        .contextMenu(forSelectionType: Identifiant.self) { ids in
            if let id = ids.first, ids.count == 1 {
                Button("Ouvrir") { etat.page = .machine(id) }
                Button("Copier l'identifiant") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(id.texte, forType: .string)
                }
            }
        } primaryAction: { ids in
            if let id = ids.first, ids.count == 1 { etat.page = .machine(id) }
        }
    }
}

/// Les capacités d'une machine, une icône chacune, à une place fixe.
private struct IconesDeCapacites: View {
    let capacites: Set<Capacite>

    var body: some View {
        HStack(spacing: 8) {
            if capacites.isEmpty {
                Image(systemName: "nosign").foregroundStyle(.secondary)
                    .help("aucune capacité")
            } else {
                ForEach(Capacite.allCases, id: \.self) { capacite in
                    Image(systemName: capacite.symbole)
                        .frame(width: 18)
                        // Absente : l'emplacement reste, l'icône non.
                        .opacity(capacites.contains(capacite) ? 1 : 0)
                        .help(capacite.explication)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(capacites.isEmpty ? "aucune capacité" : Capacite.allCases.filter { capacites.contains($0) }.map(\.libelle).joined(separator: ", "))
    }
}

/// L'écho d'une machine dans une cellule : une ligne, jamais plus.
private struct CelluleDEcho: View {
    let echo: EtatDEcho?

    var body: some View {
        if let echo {
            HStack(spacing: 6) {
                Circle().fill(echo.teinte).frame(width: 8, height: 8)
                Text(echo.libelleCourt).lineLimit(1)
            }
            .help(echo.detail.isEmpty ? echo.libelle : "\(echo.libelle) — \(echo.detail)")
        } else {
            Text("aucun").foregroundStyle(.secondary)
                .help("\(TextesEcho.absent). \(TextesEcho.commentLeLancer)")
        }
    }
}

private extension Machine {
    /// Le tri de la colonne « Écho » : du pire au meilleur, pour qu'une
    /// autre clé — l'alerte que l'écho est fait pour lever — vienne en tête.
    var rangDeLEcho: Int {
        guard let echo else { return 3 }
        switch echo.verdict {
        case .autreCle: return 0
        case .injoignable: return 1
        case .enCours, .inconnu: return 2
        case .verifie: return echo.depuis == .exterieur ? 5 : 4
        }
    }

    /// Le tri de la colonne « Capacités » : aucune, lecture, annonce, les
    /// deux — un rang par combinaison, pour que les mêmes se suivent.
    var rangDesCapacites: Int {
        (capacites.contains(.annonce) ? 2 : 0) + (capacites.contains(.lecture) ? 1 : 0)
    }
}
