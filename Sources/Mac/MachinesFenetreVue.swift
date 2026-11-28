import AppKit
import SwiftUI

/// Toutes les machines du compte, en tableau : ce que montre l'entrée
/// « Machines » de la barre latérale.
///
/// # Un tableau, pour que la colonne suivante soit une ligne
///
/// Un `Table` SwiftUI : chaque colonne est un `TableColumn`, triable par son
/// en-tête quand elle a une `value`. Ajouter la capacité, l'état de la clé ou
/// l'écho, c'est ajouter une colonne ici — rien d'autre ne bouge.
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
