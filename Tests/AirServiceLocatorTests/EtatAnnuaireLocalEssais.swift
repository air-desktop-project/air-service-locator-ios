import Foundation
import Testing
@testable import AirServiceLocator

/// L'état d'un annuaire local (décisions 70 et 86) : `paire` et `voie` lus
/// avec tolérance, et la règle vivant / parti / pas de nouvelles.
struct EtatAnnuaireLocalEssais {
    private static let speedy = "n-7MSV5RPCXBZH25PQM4ZPE5X87P"
    private static let helium = "n-4EQRD1VWYQQB1Y9C3T49Z8F8Z9"

    private static func liste(_ champsSpeedy: String, _ champsHelium: String) -> [AnnuaireLocal] {
        ReponsesDomaines.annuaires(Data("""
        [{"membre":"\(speedy)","annuaire":"\(speedy)","etat":"acceptée","adresse":"[2a01:cb19:d27:2f00:3ac9:86ff:fe47:9d54]:6630"\(champsSpeedy)},
         {"membre":"\(helium)","annuaire":"\(speedy)","etat":"acceptée","adresse":"[2a01:cb19:d27:2f00:dea6:32ff:fe55:730]:6630"\(champsHelium)}]
        """.utf8))
    }

    @Test func lesDeuxChampsSeLisent() {
        let membres = Self.liste(#","paire":"reglee","voie":"ouverte""#, #","paire":"sans-peer","voie":"tombee""#)
        #expect(membres.map(\.paire) == [.reglee, .sansPeer])
        #expect(membres.map(\.voie) == [.ouverte, .tombee])
        #expect(TextesDomaines.voie(membres[1].voie) == "Voie tombée")
    }

    /// Un champ absent, une valeur inconnue, vide, `null`, un booléen ou un
    /// nombre à la place d'une chaîne : la liste se lit, et l'écran dit « — ».
    @Test func unChampAbsentOuInconnuSeLitSansCasser() {
        let membres = Self.liste(#","paire":"autre-chose","voie":"entrouverte""#, #","paire":true,"voie":1"#)
        #expect(membres.count == 2)
        #expect(membres[0].paire == .inconnue("autre-chose"))
        #expect(membres[0].voie == .inconnue("entrouverte"))
        #expect(membres[1].paire == nil)
        #expect(membres[1].voie == nil)
        #expect(TextesDomaines.voie(membres[0].voie) == "—")
        #expect(TextesDomaines.voie(nil) == "—")
        #expect(TextesDomaines.paireFautive(membres[0]) == nil)
        let vides = Self.liste(#","paire":"","voie":"""#, #","paire":null,"voie":null"#)
        #expect(vides.map(\.paire) == [nil, nil])
        #expect(vides.map(\.voie) == [nil, nil])
    }

    @Test func vivantSiUnMembreALaVoieOuverte() {
        #expect(EtatDeLAnnuaire(membres: Self.liste(#","voie":"tombee""#, #","voie":"ouverte""#)) == .vivant)
        #expect(EtatDeLAnnuaire(membres: Self.liste(#","voie":"ouverte""#, "")) == .vivant)
    }

    @Test func partiSiAucunNestOuvertEtUnEstTombe() {
        #expect(EtatDeLAnnuaire(membres: Self.liste(#","voie":"tombee""#, "")) == .parti)
        #expect(EtatDeLAnnuaire(membres: Self.liste(#","voie":"tombee""#, #","voie":"tombee""#)) == .parti)
    }

    /// Aucune voie connue — la racine vient de redémarrer — : on n'affirme
    /// rien. Une valeur inconnue ne compte pas non plus.
    @Test func pasDeNouvellesSansVoieConnue() {
        #expect(EtatDeLAnnuaire(membres: Self.liste("", "")) == .pasDeNouvelles)
        #expect(EtatDeLAnnuaire(membres: Self.liste(#","voie":"entrouverte""#, "")) == .pasDeNouvelles)
        #expect(EtatDeLAnnuaire(membres: []) == .pasDeNouvelles)
    }

    /// Seuls comptent les membres acceptés : une voie ouverte sur une
    /// inscription en attente ne rend pas l'annuaire vivant.
    @Test func seulsLesMembresAcceptesComptent() {
        let membres = ReponsesDomaines.annuaires(Data("""
        [{"membre":"\(Self.helium)","annuaire":"\(Self.speedy)","etat":"en attente","adresse":"a:1","voie":"ouverte"}]
        """.utf8))
        #expect(EtatDeLAnnuaire(membres: membres) == .pasDeNouvelles)
    }

    /// La phrase nomme le membre par son rôle et son identité abrégée, pas
    /// par une adresse IPv6.
    @Test func unePaireMalRegleeSeDitAvecQuoiFaire() throws {
        let membres = Self.liste(#","paire":"sans-peer""#, #","paire":"peer-inconnu""#)
        let titulaire = try Identifiant.analyser(Self.speedy, genre: .annuaire).abrege
        let second = try Identifiant.analyser(Self.helium, genre: .annuaire).abrege
        #expect(TextesDomaines.paireFautive(membres[0]) == "Le titulaire (\(titulaire)) tourne sans --peer : la paire ne se réplique pas ; réglez --peer et --peer-key sur cette machine.")
        #expect(TextesDomaines.paireFautive(membres[1]) == "Le second membre (\(second)) désigne par --peer un annuaire qui n'est pas l'autre membre de la paire ; corrigez --peer et --peer-key sur cette machine.")
        for autre in [#","paire":"reglee""#, #","paire":"seul""#, ""] {
            #expect(TextesDomaines.paireFautive(Self.liste(autre, "")[0]) == nil)
        }
    }

    // MARK: - Où un membre se joint (décisions 57 et 81)

    /// Le cas du 11/2026 : le préfixe est passé de `2a01:cb19:d27:2f00::/64`
    /// à `2a01:cb19:aa5:9600::/64`. L'adresse déclarée est morte ; les
    /// locateurs ont suivi, et c'est eux que l'écran donne d'abord.
    @Test func apresUnChangementDePrefixeLesLocateursPassentDevant() {
        let membres = Self.liste(
            #","voie":"ouverte","locateurs":["[2a01:cb19:aa5:9600:3ac9:86ff:fe47:9d54]:6630"]"#,
            #","voie":"ouverte","locateurs":["[2a01:cb19:aa5:9600:dea6:32ff:fe55:730]:6630","192.0.2.7:6630"]"#)
        #expect(membres[0].ouLeJoindre == ["[2a01:cb19:aa5:9600:3ac9:86ff:fe47:9d54]:6630"])
        #expect(membres[1].ouLeJoindre == ["[2a01:cb19:aa5:9600:dea6:32ff:fe55:730]:6630", "192.0.2.7:6630"])
        // L'adresse déclarée reste lue, telle quelle, et dite pour ce qu'elle est.
        #expect(membres[0].adresse == "[2a01:cb19:d27:2f00:3ac9:86ff:fe47:9d54]:6630")
        #expect(!membres[0].adresseDeclareeSert)
        #expect(TextesDomaines.adresseDeclareeDite(membres[0]) == "ne sert plus : le membre publie ses adresses")
    }

    /// Sans locateur, c'est l'adresse déclarée qui sert — la règle des
    /// racines — et l'écran le dit.
    @Test func sansLocateurLAdresseDeclareeSert() {
        let membres = Self.liste("", #","locateurs":[]"#)
        for membre in membres {
            #expect(membre.locateurs.isEmpty)
            #expect(membre.ouLeJoindre == [membre.adresse])
            #expect(membre.adresseDeclareeSert)
            #expect(TextesDomaines.adresseDeclareeDite(membre) == "aucune adresse publiée : l'adresse déclarée à l'inscription sert")
        }
    }

    /// Une adresse déclarée encore publiée sert toujours — et la casse de
    /// l'hexadécimal n'y change rien.
    @Test func uneAdresseDeclareeEncorePublieeSert() {
        let membres = Self.liste(#","locateurs":["[2A01:CB19:D27:2F00:3AC9:86FF:FE47:9D54]:6630","192.0.2.7:6630"]"#, "")
        #expect(membres[0].adresseDeclareeSert)
        #expect(TextesDomaines.adresseDeclareeDite(membres[0]) == "figure aussi parmi les adresses publiées")
    }

    /// Une liste d'une autre forme, ou un élément qui n'est pas une chaîne :
    /// on garde ce qui se lit, et l'annuaire reste dans la liste.
    @Test func desLocateursMalFormesSeLisentSansCasser() {
        let membres = Self.liste(#","locateurs":"[2001:db8::1]:6630""#, #","locateurs":[1,"",null,"[2001:db8::2]:6630"]"#)
        #expect(membres.count == 2)
        #expect(membres[0].locateurs.isEmpty)
        #expect(membres[1].locateurs == ["[2001:db8::2]:6630"])
    }

    /// Le banc republie comme une machine : l'adresse déclarée ne bouge pas,
    /// ce qu'on lit ensuite suit les locateurs ; un retrait les garde.
    @Test func leBancSuitUneRepublication() async throws {
        let banc = AnnuaireSimule()
        _ = try await banc.ouvrirCompte(avec: CleLogicielle(), invitation: nil)
        _ = try await banc.declarerAnnuaire(adresse: "[2001:db8:1::51]:6630")
        let n = try #require(await banc.accepterAnnuaire(adresse: "[2001:db8:1::51]:6630", locateurs: ["[2001:db8:1::51]:6630"]))
        #expect(try await banc.annuairesLocaux()[0].adresseDeclareeSert)
        await banc.publier(["[2001:db8:2::51]:6630"], pour: n)
        let relu = try await banc.annuairesLocaux()[0]
        #expect(relu.adresse == "[2001:db8:1::51]:6630")
        #expect(relu.ouLeJoindre == ["[2001:db8:2::51]:6630"])
        #expect(!relu.adresseDeclareeSert)
        try await banc.retirerAnnuaire(n)
        #expect(try await banc.annuairesLocaux()[0].locateurs == ["[2001:db8:2::51]:6630"])
    }
}
