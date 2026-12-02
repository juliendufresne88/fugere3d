// selftest-v3 (v3.2) — tests Linux/macOS du module PersonnagesV3 (sans Metal).
//   swift run -c release selftest-v3 [dossier Resources] [--export dossier] [--v31 dossier Resources v3.1]
//   (--export : OBJ pour les aperçus ; --v31 : contrôles négatifs, par défaut ../v3.1/Resources)
import Foundation
import PersonnagesV3

var echecs = 0
var verifs = 0
@MainActor func check(_ ok: Bool, _ msg: @autoclosure () -> String) {
    verifs += 1
    if !ok { echecs += 1; print("  ÉCHEC : \(msg())") }
}
@MainActor func section(_ s: String) { print("— \(s)") }

let args = CommandLine.arguments
let ici = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let racine = ici.deletingLastPathComponent().deletingLastPathComponent()      // …/v3
let ressources = args.count > 1 && !args[1].hasPrefix("--") ? URL(fileURLWithPath: args[1]) : racine.appendingPathComponent("Resources")
let export: URL? = args.firstIndex(of: "--export").map { URL(fileURLWithPath: args[$0 + 1]) }
let cat = PersoCatalogue(dossier: ressources)
let fm = FileManager.default

// ---------------------------------------------------------------- outils
func signedVolume(_ m: TGModele, _ v: [Float], _ p: TGPiece) -> Double {
    var s = 0.0; var k = p.indexDebut
    while k < p.indexDebut + p.indexNombre {
        let a = Int(m.indices[k]) * 8, b = Int(m.indices[k + 1]) * 8, c = Int(m.indices[k + 2]) * 8
        let A = SIMD3<Double>(Double(v[a]), Double(v[a + 1]), Double(v[a + 2]))
        let B = SIMD3<Double>(Double(v[b]), Double(v[b + 1]), Double(v[b + 2]))
        let C = SIMD3<Double>(Double(v[c]), Double(v[c + 1]), Double(v[c + 2]))
        s += A.x * (B.y * C.z - B.z * C.y) - A.y * (B.x * C.z - B.z * C.x) + A.z * (B.x * C.y - B.y * C.x); k += 3
    }
    return s / 6
}

/// Arêtes non partagées par exactement 2 triangles, après soudure des sommets de couture (même position).
func aretesNonManifold(_ m: TGModele) -> Int {
    var id: [SIMD3<Int32>: Int32] = [:]; id.reserveCapacity(m.nombreSommets)
    var w = [Int32](repeating: 0, count: m.nombreSommets)
    for i in 0..<m.nombreSommets {
        let p = m.position(i); let k = SIMD3<Int32>(Int32((p.x * 1e5).rounded()), Int32((p.y * 1e5).rounded()), Int32((p.z * 1e5).rounded()))
        if let e = id[k] { w[i] = e } else { let e = Int32(id.count); id[k] = e; w[i] = e }
    }
    var cnt: [Int64: Int8] = [:]; cnt.reserveCapacity(m.indices.count)
    var t = 0
    while t < m.indices.count {
        let a = w[Int(m.indices[t])], b = w[Int(m.indices[t + 1])], c = w[Int(m.indices[t + 2])]
        for (x, y) in [(a, b), (b, c), (c, a)] where x != y {
            let k = Int64(min(x, y)) << 32 | Int64(max(x, y)); cnt[k, default: 0] += 1
        }
        t += 3
    }
    return cnt.values.filter { $0 != 2 }.count
}

@MainActor func verifierModele(_ m: TGModele, _ nom: String, uvUnite: Bool = true, ferme: Bool = true) {
    let nv = m.nombreSommets
    check(nv > 0 && m.nombreTriangles > 0, "\(nom) vide")
    check(m.indices.allSatisfy { Int($0) < nv }, "\(nom) : indice hors bornes")
    check(!m.sommets.contains { !$0.isFinite }, "\(nom) : NaN/Inf")
    var nMauvaises = 0, uvHors = 0
    for i in 0..<nv {
        if abs(pLength(m.normale(i)) - 1) > 1e-3 { nMauvaises += 1 }
        let u = m.uv(i)
        if uvUnite { if u.x < 0 || u.x > 1 || u.y < 0 || u.y > 1 { uvHors += 1 } } else if u.x < 0 || u.y < 0 || !u.x.isFinite { uvHors += 1 }
    }
    check(nMauvaises == 0, "\(nom) : \(nMauvaises) normales non unitaires")
    check(uvHors == 0, "\(nom) : \(uvHors) UV hors [0,1]")
    // pièces : partition contiguë des indices et des sommets, parent avant enfant
    var i0 = 0, v0 = 0
    for (k, p) in m.pieces.enumerated() {
        check(p.indexDebut == i0 && p.sommetDebut == v0, "\(nom).\(p.nom) : pièces non contiguës")
        check(p.parent < k && p.parent >= -1, "\(nom).\(p.nom) : parent \(p.parent) invalide")
        i0 += p.indexNombre; v0 += p.sommetNombre
        var k2 = p.indexDebut, horsPiece = 0, degeneres = 0
        while k2 < p.indexDebut + p.indexNombre {
            let a = Int(m.indices[k2]), b = Int(m.indices[k2 + 1]), c = Int(m.indices[k2 + 2])
            for x in [a, b, c] where x < p.sommetDebut || x >= p.sommetDebut + p.sommetNombre { horsPiece += 1 }
            if pLength(pCross(m.position(b) - m.position(a), m.position(c) - m.position(a))) < 1e-12 { degeneres += 1 }
            k2 += 3
        }
        check(horsPiece == 0, "\(nom).\(p.nom) : \(horsPiece) indices hors de la pièce")
        check(degeneres == 0, "\(nom).\(p.nom) : \(degeneres) triangles dégénérés")
        if ferme { check(signedVolume(m, m.sommets, p) > 0, "\(nom).\(p.nom) : volume ≤ 0 (orientation)") }
    }
    check(i0 == m.indices.count && v0 == nv, "\(nom) : les pièces ne couvrent pas tout le maillage")
    if ferme { let nm = aretesNonManifold(m); check(nm == 0, "\(nom) : \(nm) arêtes non fermées") }
}

// ---------------------------------------------------------------- personnages
let humanoide = ["bassin", "torse", "tete", "bras_g_haut", "bras_g_bas", "main_g", "bras_d_haut", "bras_d_bas", "main_d",
                 "jambe_g_haut", "jambe_g_bas", "pied_g", "jambe_d_haut", "jambe_d_bas", "pied_d"]
let accessoires: [PersoID: [String]] = [.capitaine: ["casquette"], .professeur: ["jello", "cerise"], .maryAnn: ["couette_g", "couette_d", "panier"],
                                        .danielSan: ["ceinture", "bandeau"]]
let samPieces = ["corps", "chandail", "tete", "bob", "aile_g", "aile_d", "queue", "patte_g_haut", "patte_g_bas", "pied_g", "patte_d_haut", "patte_d_bas", "pied_d"]

print("selftest-v3 — PersonnagesV3 \(PersonnagesVersion.chaine) — ressources : \(ressources.path)")
var tableau: [(String, PersoComptes, [Int])] = []
for id in PersoID.allCases {
    section(id.nomAffiche)
    var tris: [Int] = []
    for lod in PersoLOD.allCases {
        do {
            let m = try cat.modele(id, lod: lod)
            verifierModele(m, "\(id.fichier)_lod\(lod.rawValue)")
            check(m.lod == lod.rawValue, "lod dans l'en-tête")
            check(m.textures == ["\(id.fichier)_atlas.png"], "\(id.fichier) : nom d'atlas \(m.textures)")
            let noms = m.pieces.map(\.nom)
            for n in (id == .sam ? samPieces : humanoide + (accessoires[id] ?? [])) { check(noms.contains(n), "\(id.fichier) : pièce \(n) absente") }
            check(m.piecesTranslucides.map { m.pieces[$0].nom } == (id == .professeur ? ["jello"] : []), "\(id.fichier) : translucides inattendues")
            let b = m.boite
            check(b.min.y > -0.05 && b.min.y < 0.1, "\(id.fichier) : pieds non posés à y = 0 (\(b.min.y))")
            check(b.max.y > 1.2 && b.max.y < 2.6, "\(id.fichier) : hauteur \(b.max.y)")
            tris.append(m.nombreTriangles)
            // pose et animation de repos
            let m0 = PersoAnimation.matrices(m, id, temps: 0.7, poids: 0)
            check(m0.allSatisfy { $0 == .identity }, "\(id.fichier) : poids 0 ≠ repos")
            let ma = PersoAnimation.matrices(m, id, temps: 0.7), mb = PersoAnimation.matrices(m, id, temps: 1.9)
            check(ma.allSatisfy { $0.floats.allSatisfy(\.isFinite) }, "\(id.fichier) : matrices non finies")
            check(zip(ma, mb).contains { $0 != $1 }, "\(id.fichier) : l'idle ne bouge pas")
        } catch { check(false, "\(id.fichier) lod\(lod.rawValue) : \(error)") }
    }
    let c = PersoComptes.personnages[id.fichier]!
    check(tris == [c.haut, c.moyen, c.bas], "\(id.fichier) : comptes \(tris) ≠ PersoComptes")
    check(tris.count == 3 && tris[0] >= 8 * c.avant, "\(id.fichier) : LOD haut < 8× (\(tris.first ?? 0) / \(c.avant))")
    check(tris.count == 3 && tris[0] > tris[1] && tris[1] > tris[2], "\(id.fichier) : LOD non décroissants")
    // fichiers d'échange
    let dir = ressources.appendingPathComponent("personnages")
    let png = dir.appendingPathComponent("\(id.fichier)_atlas.png")
    let dims = pngDimensions(png)
    check(dims.map { $0 == (1024, 1024) } ?? false, "\(id.fichier) : atlas absent ou ≠ 1024² (\(String(describing: dims)))")
    let mtl = (try? String(contentsOf: dir.appendingPathComponent("\(id.fichier).mtl"), encoding: .utf8)) ?? ""
    check(mtl.contains("map_Kd \(id.fichier)_atlas.png"), "\(id.fichier).mtl ne référence pas l'atlas")
    if let h = FileHandle(forReadingAtPath: dir.appendingPathComponent("\(id.fichier).obj").path) {
        let tete = String(decoding: h.readData(ofLength: 300), as: UTF8.self); try? h.close()
        check(tete.contains("mtllib \(id.fichier).mtl"), "\(id.fichier).obj sans mtllib")
    } else { check(false, "\(id.fichier).obj absent") }
    tableau.append((id.fichier, c, tris))
}

// ---------------------------------------------------------------- Sam : radeau
section("Sam : transformation en radeau")
do {
    let sam = try SamRadeau(modele: try cat.modele(.sam, lod: .haut))
    let m = sam.modele, cible = m.cible!
    check(m.ancres.map(\.nom) == ["capitaine", "professeur", "ginger", "maryAnn", "danielSan"], "noms d'ancres \(m.ancres.map(\.nom))")
    let v0 = sam.sommets(progression: 0), v1 = sam.sommets(progression: 1)
    check(v0 == m.sommets, "p = 0 ≠ toucan de repos")
    var ecart1: Float = 0
    for i in 0..<m.nombreSommets { for k in 0..<3 { ecart1 = max(ecart1, abs(v1[i * 8 + k] - cible[i * 6 + k])) } }
    check(ecart1 < 1e-5, "p = 1 ≠ cible radeau (écart \(ecart1))")
    check(sam.progression(cycle: 0) == 0 && sam.progression(cycle: 0.5) == 1 && abs(sam.progression(cycle: 0.9999)) < 1e-3, "cycle 0→1→0")
    // continuité : pas de saut entre deux pas de 1/400 ; aller-retour identique ; même topologie (indices inchangés)
    var prec = v0, sautMax: Float = 0, sautAncre: Float = 0, sautCycle: Float = 0
    var ancPrec = sam.ancres(sommets: v0)
    var cyclePrec = sam.progression(cycle: 0)
    for k in 1...400 {
        let p = Float(k) / 400
        let v = sam.sommets(progression: p)
        for i in stride(from: 0, to: v.count, by: 8) {
            let d = pLength(PVec3(v[i] - prec[i], v[i + 1] - prec[i + 1], v[i + 2] - prec[i + 2])); sautMax = max(sautMax, d)
        }
        let an = sam.ancres(sommets: v)
        for (a, b) in zip(an, ancPrec) { sautAncre = max(sautAncre, pLength(a.position - b.position)) }
        let pc = sam.progression(cycle: Float(k) / 400); sautCycle = max(sautCycle, abs(pc - cyclePrec)); cyclePrec = pc
        prec = v; ancPrec = an
        check(an.allSatisfy { $0.position.x.isFinite && abs(pLength($0.normale) - 1) < 1e-3 }, "ancres non finies à p = \(p)")
    }
    print("  saut max d'un sommet par pas de 1/400 : \(sautMax) ; ancre : \(sautAncre) ; progression : \(sautCycle)")
    check(sautMax < 0.03, "déformation discontinue (saut \(sautMax))")
    check(sautAncre < 0.03, "ancres discontinues (saut \(sautAncre))")
    check(sautCycle <= 1 / (400 * sam.montee) + 1e-4, "cycle discontinu")
    let retour = sam.sommets(progression: sam.progression(cycle: 1.0))
    check(retour == m.sommets, "le cycle ne revient pas au toucan debout")
    // ancres sur la surface
    for a in m.ancres {
        check(a.bary.min() >= -1e-6 && abs(a.bary.sum() - 1) < 1e-5, "\(a.nom) : barycentriques \(a.bary)")
        check(a.triangle * 3 >= m.pieces[0].indexDebut && (a.triangle + 1) * 3 <= m.pieces[0].indexDebut + m.pieces[0].indexNombre, "\(a.nom) hors de la pièce corps")
    }
    for p: Float in [0, 0.25, 0.5, 0.75, 1] {
        let v = sam.sommets(progression: p)
        for (a, def) in zip(sam.ancres(sommets: v), m.ancres) {
            let t = def.triangle * 3
            let A = PVec3(v[Int(m.indices[t]) * 8], v[Int(m.indices[t]) * 8 + 1], v[Int(m.indices[t]) * 8 + 2])
            check(abs(pDot(a.position - A, a.normale)) < 1e-4, "\(a.nom) hors du plan de son triangle à p = \(p)")
        }
    }
    let an1 = sam.ancres(sommets: v1)
    for a in an1 {
        check(abs(a.position.y - 0.40) < 0.03, "\(a.nom) : hauteur du plateau \(a.position.y)")
        check(a.normale.y > 0.95, "\(a.nom) : normale non verticale \(a.normale)")
        let e = pow(abs(a.position.x / 1.95), 4) + pow(abs(a.position.z / 1.5), 4)
        check(e < 0.8, "\(a.nom) : trop près du bord du radeau (\(e))")
        // dégagement : aucune autre pièce (tête, ailes, queue, bouée) au-dessus de la zone du passager
        var genant = 0
        for (pi, p) in m.pieces.enumerated() where pi != 0 {
            for s in p.sommetDebut..<(p.sommetDebut + p.sommetNombre) {
                let q = PVec3(v1[s * 8], v1[s * 8 + 1], v1[s * 8 + 2])
                if q.y > a.position.y + 0.01, pLength(PVec3(q.x - a.position.x, 0, q.z - a.position.z)) < 0.3 { genant += 1 }
            }
        }
        check(genant == 0, "\(a.nom) : \(genant) sommets d'autres pièces sur la zone du passager")
    }
    for i in 0..<an1.count { for j in (i + 1)..<an1.count { check(pLength(an1[i].position - an1[j].position) > 0.9, "ancres \(an1[i].nom)/\(an1[j].nom) trop proches") } }
    check(sam.presence(cycle: 0) == 0 && sam.presence(cycle: 0.5) == 1 && sam.presence(cycle: 0.95) == 0, "présence des passagers")
    let e5 = sam.etat(cycle: 0.5, temps: 2)
    check(e5.matricesSam.allSatisfy { $0 == .identity }, "radeau plein : idle de Sam non annulé")
    check(e5.passagers.map(\.id) == PersoID.passagers, "ordre des passagers")
    check(e5.passagers.allSatisfy { $0.matrice.floats.allSatisfy(\.isFinite) && $0.presence == 1 }, "matrices passagers")

    if let out = export {
        try? fm.createDirectory(at: out, withIntermediateDirectories: true)
        let etapes: [(String, Float)] = [("1-debout", 0.0), ("2-etirement", 0.15), ("3-radeau-embarquement", 0.29), ("4-radeau-charge", 0.5), ("5-desetirement", 0.92)]
        var jobs: [String] = []
        for (nom, c) in etapes {
            let e = sam.etat(cycle: c, temps: 1.0)
            let v = PersoPose.appliquer(m, e.matricesSam, sommets: e.sommets)
            var objs = ["\(nom)_sam.obj"]
            try m.obj(sommets: v, mtl: "samLeToucan.mtl").write(to: out.appendingPathComponent(objs[0]), atomically: true, encoding: .utf8)
            for p in e.passagers where p.presence > 0 {
                let pm = try cat.modele(p.id, lod: .haut)
                let pv = PersoPose.appliquer(pm, PersoAnimation.matrices(pm, p.id, temps: 1.0))
                let f = "\(nom)_\(p.id.fichier).obj"
                try pm.obj(sommets: pv, matrice: p.matrice, mtl: "\(p.id.fichier).mtl").write(to: out.appendingPathComponent(f), atomically: true, encoding: .utf8)
                objs.append(f)
            }
            jobs.append("\"\(nom)\": [\(objs.map { "\"\($0)\"" }.joined(separator: ", "))]")
            print("  export \(nom) : p = \(e.progression), présence = \(sam.presence(cycle: c))")
        }
        for id in PersoID.allCases where id != .sam {
            let pm = try cat.modele(id, lod: .haut)
            try pm.obj(sommets: PersoPose.appliquer(pm, PersoAnimation.matrices(pm, id, temps: 1.0)), mtl: "\(id.fichier).mtl")
                .write(to: out.appendingPathComponent("pose_\(id.fichier).obj"), atomically: true, encoding: .utf8)
        }
        try m.obj(sommets: PersoPose.appliquer(m, PersoAnimation.matrices(m, .sam, temps: 1.0)), mtl: "samLeToucan.mtl")
            .write(to: out.appendingPathComponent("pose_samLeToucan.obj"), atomically: true, encoding: .utf8)
        // v3.2 : une pose clé par réaction (aperçus)
        for id in PersoID.allCases {
            let pm = try cat.modele(id, lod: .haut)
            for (r, tr) in [(PersoReaction.tetris, Float(0.42)), (.jello, Float(0.55)), (.seisme, Float(1.05))] {
                try pm.obj(sommets: PersoPose.appliquer(pm, PersoAnimation.matrices(pm, id, temps: 1.0, reaction: r, depuis: tr)), mtl: "\(id.fichier).mtl")
                    .write(to: out.appendingPathComponent("reaction_\(r.rawValue)_\(id.fichier).obj"), atomically: true, encoding: .utf8)
            }
        }
        try ("{" + jobs.joined(separator: ",\n") + "}").write(to: out.appendingPathComponent("etapes.json"), atomically: true, encoding: .utf8)
    }
} catch { check(false, "Sam : \(error)") }

// ---------------------------------------------------------------- v3 : formes des figurines (pièces retirées / ajoutées)
section("v3 : corrections d'après les figurines du jeu")
func sommetsPiece(_ m: TGModele, _ nom: String, cible: Bool = false) -> [PVec3] {
    guard let k = m.indexPiece(nom) else { return [] }
    let p = m.pieces[k]
    return (p.sommetDebut..<(p.sommetDebut + p.sommetNombre)).map { i in
        cible ? PVec3(m.cible![i * 6], m.cible![i * 6 + 1], m.cible![i * 6 + 2]) : m.position(i)
    }
}
/// Fraction des sommets d'une pièce dont l'UV tombe dans la tuile `t` de l'atlas 4 × 4.
func fractionTuile(_ m: TGModele, _ nom: String, _ t: Int) -> Double {
    guard let k = m.indexPiece(nom), t >= 0 else { return 0 }
    let p = m.pieces[k]; let c = Float(t % 4), r = Float(t / 4)
    var n = 0
    for i in p.sommetDebut..<(p.sommetDebut + p.sommetNombre) {
        let u = m.uv(i)
        if u.x >= c / 4 && u.x <= (c + 1) / 4 && u.y >= r / 4 && u.y <= (r + 1) / 4 { n += 1 }
    }
    return Double(n) / Double(max(p.sommetNombre, 1))
}
/// Tuile la plus utilisée par les sommets d'une pièce, en ignorant la peau et les petits détails.
@MainActor func tuileMajoritaire(_ m: TGModele, _ id: PersoID, _ nom: String, ignorer: Set<String> = ["peau", "visage", "monture", "revers"]) -> String {
    guard let k = m.indexPiece(nom) else { return "" }
    let p = m.pieces[k]; var n: [Int: Int] = [:]
    for i in p.sommetDebut..<(p.sommetDebut + p.sommetNombre) {
        let u = m.uv(i); let t = min(3, Int(u.y * 4)) * 4 + min(3, Int(u.x * 4)); n[t, default: 0] += 1
    }
    let noms = tuiles(id)
    return n.filter { $0.key < noms.count && !ignorer.contains(noms[$0.key]) }.max { $0.value < $1.value }.map { noms[$0.key] } ?? ""
}
func horiz(_ v: PVec3, _ cx: Float = 0, _ cz: Float = 0) -> Float { ((v.x - cx) * (v.x - cx) + (v.z - cz) * (v.z - cz)).squareRoot() }
func couvertureAngulaire(_ vs: [PVec3], _ cx: Float, _ cz: Float, bins: Int = 36) -> Int {
    var b = Set<Int>()
    for v in vs { let a = atan2(v.z - cz, v.x - cx); b.insert(min(bins - 1, Int((a + Float.pi) / (2 * Float.pi) * Float(bins)))) }
    return b.count
}
let resumeURL = ressources.appendingPathComponent("personnages/resume.json")
let resume = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: resumeURL))) as? [String: Any])?["personnages"] as? [String: [String: Any]] ?? [:]
check(resume.count == 6, "resume.json illisible ou incomplet")
@MainActor func tuiles(_ id: PersoID) -> [String] { resume[id.fichier]?["tuiles"] as? [String] ?? [] }
@MainActor func elements(_ id: PersoID) -> [String] { resume[id.fichier]?["elements"] as? [String] ?? [] }
@MainActor func tuile(_ id: PersoID, _ nom: String) -> Int { tuiles(id).firstIndex(of: nom) ?? -1 }
@MainActor func teteCentre(_ id: PersoID) -> PVec3 {
    let c = (resume[id.fichier]?["tete"] as? [String: Any])?["centre"] as? [Double] ?? [0, 0, 0]
    return PVec3(Float(c[0]), Float(c[1]), Float(c[2]))
}
@MainActor func teteNombre(_ id: PersoID, _ cle: String) -> Float { Float((resume[id.fichier]?["tete"] as? [String: Any])?[cle] as? Double ?? 0) }

let piecesRetirees: [PersoID: [String]] = [.capitaine: ["canne", "barbe", "moustache"], .professeur: ["assiette", "noeud", "noeud_papillon"],
    .ginger: ["chapeau"], .maryAnn: ["chignon", "tablier", "robe"], .danielSan: ["casquette", "ballon"], .sam: ["bouee", "huppe"]]
let tuilesRetirees: [PersoID: [String]] = [.capitaine: ["barbe", "bois", "metal", "leurre", "bouchon", "fil", "casquette", "visiere"],
    .professeur: ["gilet", "noeud", "assiette"], .ginger: ["paille", "ruban", "petale", "coeur"], .maryAnn: ["robe", "tablier"],
    .danielSan: ["casquette", "camisole", "short", "ballon"], .sam: ["bouee"]]
let tuilesAjoutees: [PersoID: [String]] = [.capitaine: ["casquette_blanche", "visiere_noire", "bande_noire", "insigne_or", "chandail_bleu", "pantalon_beige"],
    .professeur: ["chemise_blanche", "pantalon_fonce", "cheveux_gris", "jello"], .ginger: ["robe_verte", "cheveux_roux"], .maryAnn: ["haut_rose", "jean", "cheveux_bruns"],
    .danielSan: ["haut_blanc", "pantalon_blanc", "ceinture_noire", "bandeau_rouge"], .sam: ["chandail_rouge", "bob_blanc", "bavette_blanche", "bec"]]
let elementsAttendus: [PersoID: [String]] = [.capitaine: ["visage_rase", "casquette_capitaine", "visiere_noire", "insigne_dore", "corps_rond_bleu", "pantalon_beige"],
    .professeur: ["haut_blanc", "pantalon_fonce", "lunettes_rondes", "jello_dans_les_mains"], .ginger: ["tete_nue", "robe_verte_courte", "cheveux_roux_volumineux"],
    .maryAnn: ["haut_rose", "jean_bleu", "couettes"], .danielSan: ["bandeau_rouge", "pantalon_blanc_long", "ceinture_noire", "haut_blanc", "mains_libres"],
    .sam: ["chandail_rouge", "gros_bec_orange", "bob_blanc_sur_la_tete", "bavette_blanche"]]
let elementsInterdits = ["barbe", "moustache", "canne", "canne_a_peche", "noeud_papillon", "assiette", "chapeau", "grand_chapeau", "robe_longue",
                         "robe_vichy", "tablier", "chignon", "casquette_baseball", "short", "bouee", "huppe"]
for id in PersoID.allCases {
    for lod in PersoLOD.allCases {
        guard let m = try? cat.modele(id, lod: lod) else { check(false, "\(id.fichier) lod\(lod.rawValue) illisible"); continue }
        let noms = Set(m.pieces.map(\.nom))
        for n in piecesRetirees[id] ?? [] { check(!noms.contains(n), "\(id.fichier)_lod\(lod.rawValue) : la pièce retirée « \(n) » existe encore") }
    }
    let t = tuiles(id), e = elements(id)
    for n in tuilesRetirees[id] ?? [] { check(!t.contains(n), "\(id.fichier) : tuile retirée « \(n) » encore dans l'atlas") }
    for n in tuilesAjoutees[id] ?? [] { check(t.contains(n), "\(id.fichier) : nouvelle tuile « \(n) » absente") }
    for n in elementsAttendus[id] ?? [] { check(e.contains(n), "\(id.fichier) : élément « \(n) » absent") }
    for n in elementsInterdits { check(!e.contains(n), "\(id.fichier) : élément retiré « \(n) » présent") }
}
do {
    // Capitaine : ni barbe ni canne, vraie casquette de capitaine au-dessus des yeux
    let m = try cat.modele(.capitaine, lod: .haut); let hc = teteCentre(.capitaine)
    let b = m.boite
    check(b.max.y < 2.10 && b.min.x > -0.60, "capitaine : encombrement de canne à pêche (\(b.min.x), \(b.max.y))")
    let barbe = sommetsPiece(m, "tete").filter { $0.y > hc.y - 0.25 && $0.y < hc.y - 0.10 && abs($0.x) < 0.15 && $0.z > hc.z + 0.24 }
    check(barbe.isEmpty, "capitaine : \(barbe.count) sommets de barbe devant le menton")
    let cq = sommetsPiece(m, "casquette"), tt = sommetsPiece(m, "tete")
    check(!cq.isEmpty && m.pieces[m.indexPiece("casquette")!].parent == m.indexPiece("tete")!, "capitaine : casquette absente ou pas liée à la tête")
    check((cq.map { horiz($0) }.max() ?? 0) > 0.30, "capitaine : calotte qui ne déborde pas")
    check((cq.map(\.y).max() ?? 0) > (tt.map(\.y).max() ?? 9), "capitaine : la casquette ne couvre pas le crâne")
    check(cq.contains { $0.z > hc.z + 0.33 }, "capitaine : visière absente")
    check((cq.map(\.y).min() ?? 0) > hc.y + 0.06, "capitaine : la casquette descend sur les yeux")
    check(tuileMajoritaire(m, .capitaine, "casquette") == "casquette_blanche", "capitaine : calotte non blanche")
    check(tuileMajoritaire(m, .capitaine, "torse") == "chandail_bleu", "capitaine : corps non bleu")
    check(fractionTuile(m, "jambe_g_haut", tuile(.capitaine, "pantalon_beige")) == 1, "capitaine : jambes non beiges")

    // Professeur : plus de nœud papillon ni d'assiette, le Jell-O repose dans les mains
    let p = try cat.modele(.professeur, lod: .haut)
    let ij = p.indexPiece("jello")
    check(ij != nil && p.pieces[ij!].parent == p.indexPiece("torse")! && p.pieces[ij!].translucide, "professeur : Jell-O absent, mal rattaché ou opaque")
    let jv = sommetsPiece(p, "jello"), jy = jv.map(\.y).min() ?? 0, jx = jv.map(\.x).reduce(0, +) / Float(max(jv.count, 1))
    let mg = sommetsPiece(p, "main_g"), md = sommetsPiece(p, "main_d")
    let mains = (mg + md).map(\.y)
    let xg = mg.map(\.x).reduce(0, +) / Float(max(mg.count, 1)), xd = md.map(\.x).reduce(0, +) / Float(max(md.count, 1))
    check(jy >= (mains.min() ?? 9) && jy <= (mains.max() ?? 0) && jx < xg && jx > xd, "professeur : Jell-O pas posé dans les mains (base \(jy), mains \(mains.min() ?? 0)…\(mains.max() ?? 0))")
    let noeud = sommetsPiece(p, "torse").filter { $0.y > 1.43 && $0.y < 1.49 && abs($0.x) > 0.02 && abs($0.x) < 0.09 && $0.z > 0.125 }
    check(noeud.isEmpty, "professeur : \(noeud.count) sommets de nœud papillon au cou")
    check(tuileMajoritaire(p, .professeur, "torse") == "chemise_blanche", "professeur : haut non blanc")
    check(fractionTuile(p, "jambe_g_haut", tuile(.professeur, "pantalon_fonce")) == 1, "professeur : pantalon non foncé")

    // Ginger : tête nue, robe courte
    let g = try cat.modele(.ginger, lod: .haut); let gc = teteCentre(.ginger)
    let rmax = sommetsPiece(g, "tete").map { horiz($0, gc.x, gc.z) }.max() ?? 9
    check(rmax < 0.40, "ginger : bord de grand chapeau détecté (rayon \(rmax))")
    let ourlet = sommetsPiece(g, "bassin").map(\.y).min() ?? 0
    check(ourlet > 0.55, "ginger : robe trop longue (ourlet à y = \(ourlet), genou à 0,45)")
    check(fractionTuile(g, "bassin", tuile(.ginger, "robe_verte")) == 1, "ginger : robe non verte")
    check(fractionTuile(g, "tete", tuile(.ginger, "cheveux_roux")) > 0.4, "ginger : chevelure rousse peu volumineuse")

    // v3.1 : léger quadrillage blanc (vichy) sur la tuile du haut rose de Mary Ann, lu dans l'atlas PNG.
    // Bandes de 16 px de tuile (8 carreaux par tuile de 256) : on compare les carreaux roses purs aux croisements des bandes.
    do {
        let img = try lirePNG(ressources.appendingPathComponent("personnages/maryAnn_atlas.png"))
        let ti = tuile(.maryAnn, "haut_rose"), T = img.largeur / 4, pad = 8 * T / 256
        check(ti >= 0, "maryAnn : tuile haut_rose absente")
        let x0 = (ti % 4) * T, y0 = (ti / 4) * T
        func bande(_ k: Int) -> Bool { (k * 256 / T / 16) % 2 == 0 }
        var rose = [Double](repeating: 0, count: 3), croix = rose, nr = 0.0, nc = 0.0
        var lignes = [Double](repeating: 0, count: T)   // luminance moyenne par rangée de pixels (périodicité)
        for y in pad..<(T - pad) {
            for x in pad..<(T - pad) {
                let v = (0..<3).map { img.valeur(x0 + x, y0 + y, $0) }
                lignes[y] += v.reduce(0, +) / 3
                if !bande(x) && !bande(y) { for c in 0..<3 { rose[c] += v[c] }; nr += 1 }
                if bande(x) && bande(y) { for c in 0..<3 { croix[c] += v[c] }; nc += 1 }
            }
        }
        rose = rose.map { $0 / max(nr, 1) }; croix = croix.map { $0 / max(nc, 1) }
        let ecart = (0..<3).map { croix[$0] - rose[$0] }.reduce(0, +) / 3
        let figurineRose = [0.95, 0.5, 0.6]
        check((0..<3).allSatisfy { abs(rose[$0] - figurineRose[$0]) < 0.10 }, "maryAnn : carreaux du haut pas du rose de la figurine (\(rose))")
        check(ecart > 0.04, "maryAnn : quadrillage absent ou invisible sur le haut rose (écart \(ecart))")
        check(ecart < 0.20, "maryAnn : quadrillage trop marqué, la figurine l'a léger (écart \(ecart))")
        check(croix[1] > rose[1] && croix[2] > rose[2], "maryAnn : les bandes du quadrillage ne sont pas plus blanches")
        // périodicité : les rangées « bande » sont plus claires que les rangées « rose » sur toute la hauteur de la tuile
        let lb = (pad..<(T - pad)).filter { bande($0) }.map { lignes[$0] }, lr = (pad..<(T - pad)).filter { !bande($0) }.map { lignes[$0] }
        check((lb.min() ?? 0) > (lr.max() ?? 1), "maryAnn : quadrillage irrégulier (rangées claires et roses mêlées)")
        print("  maryAnn : quadrillage du haut — rose \(rose.map { String(format: "%.3f", $0) }), croisements +\(String(format: "%.3f", ecart))")
    } catch { check(false, "maryAnn : atlas illisible (\(error))") }

    // Mary Ann : haut rose + jean, couettes
    let ma = try cat.modele(.maryAnn, lod: .haut); let mc = teteCentre(.maryAnn), mh = teteNombre(.maryAnn, "demi_hauteur")
    let bas = sommetsPiece(ma, "bassin")
    check((bas.map(\.y).min() ?? 0) > 0.6 && (bas.map(\.z).max() ?? 9) < 0.2, "maryAnn : jupe ou tablier détecté au bassin")
    for j in ["jambe_g_haut", "jambe_g_bas", "jambe_d_haut", "jambe_d_bas", "bassin"] {
        check(fractionTuile(ma, j, tuile(.maryAnn, "jean")) == 1, "maryAnn : \(j) pas en jean")
    }
    check(tuileMajoritaire(ma, .maryAnn, "torse") == "haut_rose", "maryAnn : haut non rose")
    check((sommetsPiece(ma, "tete").map(\.y).max() ?? 9) < mc.y + mh + 0.06, "maryAnn : chignon détecté sur le dessus")
    for (n, s) in [("couette_g", Float(1)), ("couette_d", Float(-1))] {
        let v = sommetsPiece(ma, n)
        let cx = v.map(\.x).reduce(0, +) / Float(max(v.count, 1))
        check(!v.isEmpty && cx * s > 0.2, "maryAnn : \(n) pas sur le côté (x = \(cx))")
        check((v.map(\.y).min() ?? 9) < mc.y - 0.15, "maryAnn : \(n) ne pend pas")
        check(fractionTuile(ma, n, tuile(.maryAnn, "cheveux_bruns")) > 0.6, "maryAnn : \(n) pas en cheveux bruns")
    }

    // Daniel San : bandeau, pantalon long blanc, ceinture noire bien visible
    let d = try cat.modele(.danielSan, lod: .haut); let dc = teteCentre(.danielSan)
    let td = sommetsPiece(d, "tete") + sommetsPiece(d, "bandeau")
    check((td.map(\.z).min() ?? -9) > dc.z - 0.30 && (td.map(\.y).max() ?? 9) < dc.y + 0.28, "danielSan : visière ou dôme de casquette détecté")
    let bd = sommetsPiece(d, "bandeau")
    check(fractionTuile(d, "bandeau", tuile(.danielSan, "bandeau_rouge")) == 1, "danielSan : bandeau non rouge")
    check(couvertureAngulaire(bd, dc.x, dc.z) == 36, "danielSan : le bandeau ne fait pas le tour de la tête")
    for j in ["jambe_g_haut", "jambe_g_bas", "jambe_d_haut", "jambe_d_bas"] {
        check(fractionTuile(d, j, tuile(.danielSan, "pantalon_blanc")) == 1, "danielSan : \(j) pas en pantalon blanc (jambes nues ?)")
    }
    check((sommetsPiece(d, "jambe_g_bas").map(\.y).min() ?? 9) < 0.15, "danielSan : pantalon qui n'atteint pas la cheville")
    let ce = sommetsPiece(d, "ceinture")
    check(fractionTuile(d, "ceinture", tuile(.danielSan, "ceinture_noire")) == 1, "danielSan : ceinture non noire")
    let ry = (ce.map(\.y).min() ?? 0, ce.map(\.y).max() ?? 0)
    let rTissu = (sommetsPiece(d, "bassin") + sommetsPiece(d, "torse")).filter { $0.y > 0.88 && $0.y < 0.98 }.map { horiz($0) }.max() ?? 9
    check((ce.map { horiz($0) }.max() ?? 0) > rTissu + 0.02, "danielSan : ceinture cachée dans le kimono")
    // v3.1 : plus de ballon (pièce, tuile, animation) ; bras le long du corps, mains hors de la ceinture
    for lod in PersoLOD.allCases {
        let ml = try cat.modele(.danielSan, lod: lod)
        check(ml.indexPiece("ballon") == nil, "danielSan_lod\(lod.rawValue) : la pièce ballon existe encore")
    }
    check(!tuiles(.danielSan).contains("ballon"), "danielSan : tuile ballon encore dans l'atlas")
    for tt in stride(from: Float(0), to: 6, by: 0.37) {
        check(!PersoAnimation.repos(.danielSan, temps: tt).keys.contains("ballon"), "danielSan : animation du ballon encore présente (t = \(tt))")
    }
    let rCeinture = ce.map { horiz($0) }.max() ?? 9
    let mainsDaniel = sommetsPiece(d, "main_g") + sommetsPiece(d, "main_d")
    check(!mainsDaniel.isEmpty && mainsDaniel.allSatisfy { horiz($0) > rCeinture || $0.y < ry.0 || $0.y > ry.1 }, "danielSan : une main recouvre la ceinture")
    check((mainsDaniel.map(\.y).max() ?? 9) < 1.0 && (mainsDaniel.map { abs($0.x) }.min() ?? 0) > 0.25, "danielSan : mains pas le long du corps")
    check(sommetsPiece(d, "main_g").allSatisfy { $0.x > 0 } && sommetsPiece(d, "main_d").allSatisfy { $0.x < 0 }, "danielSan : mains croisées")
    check(tuileMajoritaire(d, .danielSan, "torse") == "haut_blanc", "danielSan : haut non blanc")

    // Sam : chandail rouge (plus de bouée), gros bec, bob posé sur la tête
    let s = try cat.modele(.sam, lod: .haut); let sc = teteCentre(.sam), R = teteNombre(.sam, "rayon"), wz = teteNombre(.sam, "echelle_z")
    check(fractionTuile(s, "chandail", tuile(.sam, "chandail_rouge")) == 1, "sam : chandail non rouge")
    let ch = sommetsPiece(s, "chandail")
    check((ch.map(\.y).min() ?? 9) < 0.7 && (ch.map(\.y).max() ?? 0) > 0.9, "sam : le chandail ne couvre pas le ventre")
    let ib = s.indexPiece("bob")
    check(ib != nil && s.pieces[ib!].parent == s.indexPiece("tete")!, "sam : bob absent ou pas rattaché à la tête")
    let bob = sommetsPiece(s, "bob")
    let q = bob.map { v -> Float in let w = PVec3((v.x - sc.x) / R, (v.y - sc.y) / R, (v.z - sc.z) / (R * wz)); return pLength(w) }
    check((q.min() ?? 0) >= 0.995, "sam : le bob s'enfonce dans la tête (\(q.min() ?? 0))")
    check((q.min() ?? 9) <= 1.03, "sam : le bob flotte au-dessus de la tête (\(q.min() ?? 9))")
    let bx = bob.map(\.x).reduce(0, +) / Float(max(bob.count, 1))
    check(abs(bx) < 0.01 && (bob.map(\.y).max() ?? 0) > sc.y + R, "sam : bob décentré ou trop bas")
    check(fractionTuile(s, "bob", tuile(.sam, "bob_blanc")) == 1, "sam : bob non blanc")
    let bec = sommetsPiece(s, "tete").filter { $0.z > sc.z + 0.3 }
    let ey = (bec.map(\.y).max() ?? 0) - (bec.map(\.y).min() ?? 0), ex = (bec.map(\.x).max() ?? 0) - (bec.map(\.x).min() ?? 0)
    check(ey >= 0.30 && ex >= 0.23, "sam : bec pas assez gros (hauteur \(ey), largeur \(ex) ; v2 : 0,269 / 0,187)")
    print("  bec de Sam : hauteur \(ey), largeur \(ex) (v2 : 0.269 / 0.187)")
    // Radeau : le bord vient du chandail étiré (boudin fermé autour du plateau, sous le dessus du radeau)
    let rim = sommetsPiece(s, "chandail", cible: true)
    let e = rim.map { v -> Float in pow(pow(abs(v.x / 1.95), 4) + pow(abs(v.z / 1.5), 4), 0.25) }
    check((e.min() ?? 0) > 0.9 && (e.max() ?? 9) < 1.1, "radeau : chandail pas sur le bord (\(e.min() ?? 0)…\(e.max() ?? 0))")
    check((rim.map(\.y).min() ?? 0) > 0.12 && (rim.map(\.y).max() ?? 9) < 0.37, "radeau : boudin hors de la hauteur du bord")
    check(couvertureAngulaire(rim, 0, 0) == 36, "radeau : le boudin ne fait pas le tour")
} catch { check(false, "v3 : \(error)") }

// ---------------------------------------------------------------- v3.2 : doigts, visages, vêtements, animations
section("v3.2 : doigts, traits du visage, vêtements")
/// Nombre de morceaux fermés (composantes connexes après soudure des sommets de couture) d'une pièce.
func composantes(_ m: TGModele, _ nom: String) -> Int {
    guard let k = m.indexPiece(nom) else { return 0 }
    let p = m.pieces[k]
    var id: [SIMD3<Int32>: Int] = [:]; var w = [Int](repeating: 0, count: p.sommetNombre)
    for i in 0..<p.sommetNombre {
        let q = m.position(p.sommetDebut + i)
        let c = SIMD3<Int32>(Int32((q.x * 1e5).rounded()), Int32((q.y * 1e5).rounded()), Int32((q.z * 1e5).rounded()))
        if let e = id[c] { w[i] = e } else { let e = id.count; id[c] = e; w[i] = e }
    }
    var par = Array(0..<id.count)
    func racine(_ x: Int) -> Int { var x = x; while par[x] != x { par[x] = par[par[x]]; x = par[x] }; return x }
    var t = p.indexDebut
    while t < p.indexDebut + p.indexNombre {
        let a = racine(w[Int(m.indices[t]) - p.sommetDebut])
        for j in 1...2 { let b = racine(w[Int(m.indices[t + j]) - p.sommetDebut]); if a != b { par[b] = a } }
        t += 3
    }
    return Set((0..<id.count).map { racine($0) }).count
}
func centroide(_ v: [PVec3]) -> PVec3 { v.isEmpty ? PVec3(repeating: .nan) : v.reduce(PVec3.zero, +) / Float(v.count) }
/// Doigts détectés sur une main : morceaux fermés de la pièce moins la paume.
func doigts(_ m: TGModele, _ main: String) -> Int { max(0, composantes(m, main) - 1) }
/// Traits du visage articulés présents (pièces animables).
let piecesVisage = ["sourcil_g", "sourcil_d", "paupiere_g", "paupiere_d", "bouche", "levre_inf"]
func traitsPresents(_ m: TGModele) -> [String] { piecesVisage.filter { m.indexPiece($0) != nil } }
/// Plis du bas de pantalon : coefficient de variation du rayon dans une tranche au-dessus de la cheville.
func variationRayon(_ m: TGModele, _ nom: String, y0: Float, y1: Float) -> Float {
    let v = sommetsPiece(m, nom).filter { $0.y > y0 && $0.y < y1 }
    guard v.count > 8 else { return 0 }
    let c = centroide(v); let r = v.map { horiz($0, c.x, c.z) }
    let moy = r.reduce(0, +) / Float(r.count)
    let sd = (r.map { ($0 - moy) * ($0 - moy) }.reduce(0, +) / Float(r.count)).squareRoot()
    return sd / max(moy, 1e-6)
}
@MainActor func details(_ id: PersoID) -> [String: Any] { resume[id.fichier]?["details"] as? [String: Any] ?? [:] }
let humains = PersoID.allCases.filter { $0 != .sam }
let chevilles: [PersoID: Float] = [.capitaine: 0.10, .professeur: 0.10, .maryAnn: 0.09, .danielSan: 0.10]
do {
    let racineJSON = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: resumeURL))) as? [String: Any]) ?? [:]
    check(racineJSON["version"] as? String == "3.2.0", "resume.json : version ≠ 3.2.0")
    check(PersonnagesVersion.chaine.hasPrefix("3.2.0"), "PersonnagesVersion ≠ 3.2.0")
    for id in PersoID.allCases {
        let dt = details(id)
        let tv = dt["traits_visage"] as? [String] ?? []
        for lod in PersoLOD.allCases {
            let m = try cat.modele(id, lod: lod), n = "\(id.fichier)_lod\(lod.rawValue)"
            // doigts : 4 doigts + pouce sur chaque main, à tous les LOD
            if id != .sam {
                for main in ["main_g", "main_d"] { check(doigts(m, main) == 5, "\(n) : \(main) a \(doigts(m, main)) doigts (5 attendus)") }
            }
            // traits du visage articulés
            let attendus = id == .sam ? ["sourcil_g", "sourcil_d", "paupiere_g", "paupiere_d"] : piecesVisage
            check(traitsPresents(m) == attendus, "\(n) : traits du visage \(traitsPresents(m)) ≠ \(attendus)")
            let it = m.indexPiece("tete")
            for p in ["sourcil_g", "sourcil_d", "paupiere_g", "paupiere_d", "bouche"] where m.indexPiece(p) != nil {
                check(m.indexPiece(p).map { m.pieces[$0].parent } == it, "\(n) : \(p) pas rattaché à la tête")
            }
            if let il = m.indexPiece("levre_inf") { check(m.pieces[il].parent == m.indexPiece("bouche"), "\(n) : levre_inf pas rattachée à la bouche") }
        }
        let m = try cat.modele(id, lod: .haut), hc = teteCentre(id)
        if id != .sam {
            let dg = dt["doigts"] as? [String: Int] ?? [:]
            check(dg["main_g"] == 5 && dg["main_d"] == 5, "\(id.fichier) : resume.json doigts \(dg)")
            // doigts plus longs que larges, partant de la paume (au-delà du poignet)
            for main in ["main_g", "main_d"] {
                guard let k = m.indexPiece(main) else { check(false, "\(id.fichier) : \(main) absente"); continue }
                let piv = m.pieces[k].pivot
                let dmax = sommetsPiece(m, main).map { pLength($0 - piv) }.max() ?? 0
                check(dmax > 0.08 && dmax < 0.22, "\(id.fichier) : \(main) longueur \(dmax)")
            }
            for e in ["sourcils", "paupieres", "narines", "levres", "bouche_ouvrable", "mains_a_doigts"] { check(elements(id).contains(e), "\(id.fichier) : élément \(e) absent") }
            check(tv == ["yeux", "paupieres", "sourcils", "nez", "narines", "bouche", "levres"], "\(id.fichier) : traits_visage \(tv)")
            for t in ["levres", "bouche_int"] { check(tuiles(id).contains(t), "\(id.fichier) : tuile \(t) absente") }
            check(fractionTuile(m, "levre_inf", tuile(id, "levres")) == 1, "\(id.fichier) : lèvre inférieure pas de la couleur des lèvres")
            // disposition : sourcils au-dessus des paupières, bouche dessous, tout sur la face avant, symétrique
            let sg = centroide(sommetsPiece(m, "sourcil_g")), sd = centroide(sommetsPiece(m, "sourcil_d"))
            let pg = centroide(sommetsPiece(m, "paupiere_g")), pd = centroide(sommetsPiece(m, "paupiere_d"))
            let bo = centroide(sommetsPiece(m, "bouche")), li = centroide(sommetsPiece(m, "levre_inf"))
            check(sg.y > pg.y + 0.02 && sd.y > pd.y + 0.02, "\(id.fichier) : sourcils pas au-dessus des yeux (\(sg.y) / \(pg.y))")
            check(bo.y < pg.y - 0.10 && bo.y < hc.y - 0.08 && li.y < bo.y, "\(id.fichier) : bouche mal placée (\(bo.y), tête \(hc.y))")
            check(abs(sg.x + sd.x) < 0.005 && abs(sg.y - sd.y) < 0.005 && abs(pg.x + pd.x) < 0.005, "\(id.fichier) : visage asymétrique")
            check(sg.x > 0.02 && pg.x > 0.02, "\(id.fichier) : côtés gauche/droite inversés")
            check([sg, sd, pg, pd, bo].allSatisfy { $0.z > hc.z + 0.12 }, "\(id.fichier) : traits pas sur la face avant")
            check(abs(bo.x) < 0.003, "\(id.fichier) : bouche décentrée")
            for p in ["paupiere_g", "paupiere_d"] {
                guard let k = m.indexPiece(p) else { check(false, "\(id.fichier) : \(p) absente"); continue }
                let piv = m.pieces[k].pivot
                check(sommetsPiece(m, p).allSatisfy { pLength($0 - piv) < 0.06 }, "\(id.fichier) : \(p) loin de l'œil")
            }
            // vêtements : plis, coutures, bords notés et visibles
            for cle in ["plis", "coutures", "bords"] { check(!((dt[cle] as? [String]) ?? []).isEmpty, "\(id.fichier) : aucun élément « \(cle) »") }
            if let y = chevilles[id] {
                let cv = variationRayon(m, "jambe_g_bas", y0: y + 0.05, y1: y + 0.12)
                check(cv > 0.10, "\(id.fichier) : pas de plis au bas du pantalon (variation \(cv))")
            }
        } else {
            check(tv == ["yeux", "paupieres", "sourcils", "bec", "narines"], "sam : traits_visage \(tv)")
            for cle in ["plis", "coutures", "bords"] { check(!((dt[cle] as? [String]) ?? []).isEmpty, "sam : aucun élément « \(cle) »") }
            check(m.indexPiece("bouche") == nil, "sam : le bec ne doit pas avoir de « bouche » humaine")
            // radeau : les nouvelles pièces de la tête suivent la tête (pas repliées sous le radeau)
            for p in ["sourcil_g", "sourcil_d", "paupiere_g", "paupiere_d"] {
                let c = centroide(sommetsPiece(m, p, cible: true))
                check(c.y > 0.40 && c.z > 0.8, "sam : \(p) mal placé sur le radeau (\(c))")
            }
        }
    }
    // décisions de Julien conservées (rappel explicite en v3.2)
    let cap = try cat.modele(.capitaine, lod: .haut)
    check(cap.indexPiece("casquette") != nil && cap.indexPiece("canne") == nil && cap.indexPiece("barbe") == nil, "capitaine : décisions v3")
    let gi = try cat.modele(.ginger, lod: .haut)
    let ourletG = sommetsPiece(gi, "bassin").map(\.y).min() ?? 0
    check(ourletG > 0.57 && ourletG < 0.60, "ginger : ourlet à y = \(ourletG) (attendu ≈ 0,59)")
    check(gi.indexPiece("chapeau") == nil, "ginger : chapeau")
} catch { check(false, "v3.2 : \(error)") }

section("v3.2 : animations (idle en boucle, réactions Tetris / Jell-O / séisme)")
/// Plus grand déplacement d'un sommet entre deux jeux de matrices.
func ecartMax(_ m: TGModele, _ a: [PMat4], _ b: [PMat4]) -> Float {
    let va = PersoPose.appliquer(m, a), vb = PersoPose.appliquer(m, b)
    var d: Float = 0
    for i in stride(from: 0, to: va.count, by: 8) { d = max(d, pLength(PVec3(va[i] - vb[i], va[i + 1] - vb[i + 1], va[i + 2] - vb[i + 2]))) }
    return d
}
func ecartMatrices(_ a: [PMat4], _ b: [PMat4]) -> Float {
    zip(a, b).map { zip($0.floats, $1.floats).map { abs($0 - $1) }.max() ?? 0 }.max() ?? 0
}
let piecesReaction: [PersoID: [String]] = [
    .capitaine: ["bassin", "torse", "tete", "bras_g_haut", "bras_d_haut", "jambe_g_haut", "jambe_g_bas", "pied_g", "sourcil_g", "paupiere_g", "levre_inf"],
    .professeur: ["bassin", "torse", "tete", "jello", "jambe_g_haut", "sourcil_g", "paupiere_g", "levre_inf"],
    .ginger: ["bassin", "torse", "tete", "bras_g_haut", "bras_d_haut", "jambe_g_haut", "sourcil_g", "paupiere_g", "levre_inf"],
    .maryAnn: ["bassin", "torse", "tete", "bras_g_haut", "panier", "couette_g", "couette_d", "jambe_g_haut", "sourcil_g", "paupiere_g", "levre_inf"],
    .danielSan: ["bassin", "torse", "tete", "bras_g_haut", "bras_d_haut", "jambe_g_haut", "sourcil_g", "paupiere_g", "levre_inf"],
    .sam: ["corps", "tete", "aile_g", "aile_d", "patte_g_haut", "paupiere_g", "sourcil_g"]]
var tableauAnim: [(String, String, Int, Int, Float)] = []
for id in PersoID.allCases {
    do {
        let bas = try cat.modele(id, lod: .bas)
        let noms = Set(bas.pieces.map(\.nom))
        // ---- idle : boucle exacte de 12 s, clés, clignements
        let P = PersoAnimation.periodeRepos
        var ecartBoucle: Float = 0
        for t: Float in [0, 0.37, 1.9, 4.25, 7.7, 11.6] {
            ecartBoucle = max(ecartBoucle, ecartMatrices(PersoAnimation.matrices(bas, id, temps: t), PersoAnimation.matrices(bas, id, temps: t + P)))
            ecartBoucle = max(ecartBoucle, ecartMatrices(PersoAnimation.matrices(bas, id, temps: t), PersoAnimation.matrices(bas, id, temps: t + 3 * P)))
        }
        check(ecartBoucle < 1e-4, "\(id.fichier) : l'idle ne boucle pas sur \(P) s (écart \(ecartBoucle))")
        let ci = PersoAnimation.clipRepos(id)
        check(ci.boucle && ci.erreurs().isEmpty, "\(id.fichier) : clip idle \(ci.erreurs())")
        check(ci.pieces.allSatisfy { noms.contains($0) }, "\(id.fichier) : l'idle anime des pièces absentes \(ci.pieces.filter { !noms.contains($0) })")
        for p in ["paupiere_g", "paupiere_d"] + (id == .sam ? ["corps", "tete"] : ["bassin", "torse", "tete", "sourcil_g"]) {
            check(ci.pieces.contains(p), "\(id.fichier) : idle sans clé pour \(p)")
        }
        let a0 = PersoAnimation.articulations(id, temps: 1.0, reaction: nil, depuis: 0)
        for (nom, a) in a0 { let c = ci.articulations(temps: 1.0)[nom]; check(c != nil && pLength(c!.rotation - a.rotation) < 1e-4, "\(id.fichier) : clé idle ≠ idle procédural (\(nom))") }
        let fermetures = stride(from: Float(0), to: P, by: 0.01).map { PersoAnimation.fermeturePaupieres(id, temps: $0) }
        check((fermetures.max() ?? 0) > 0.95 && fermetures.filter { $0 == 0 }.count > 1000, "\(id.fichier) : clignements absents ou permanents")
        // ---- réactions
        for r in PersoReaction.allCases {
            let c = PersoAnimation.clip(id, r), n = "\(id.fichier).\(r.rawValue)"
            check(c.erreurs().isEmpty, "\(n) : \(c.erreurs())")
            check(c.duree == r.duree && !c.boucle, "\(n) : durée / boucle")
            for p in piecesReaction[id] ?? [] where r != .tetris || !(id == .professeur && p.hasPrefix("bras")) {
                check(c.pieces.contains(p), "\(n) : pas de clé pour \(p)")
            }
            check(c.pieces.allSatisfy { noms.contains($0) }, "\(n) : pièces inconnues \(c.pieces.filter { !noms.contains($0) })")
            check(!c.pieces.contains("ballon") && !c.pieces.contains("canne") && !c.pieces.contains("chapeau"), "\(n) : anime une pièce retirée")
            // retour au repos : avant 0 et à partir de la durée, exactement l'idle
            let t = Float(3.3)
            let idle = PersoAnimation.matrices(bas, id, temps: t)
            check(PersoAnimation.matrices(bas, id, temps: t, reaction: r, depuis: r.duree) == idle, "\(n) : pas de retour au repos à t = durée")
            check(PersoAnimation.matrices(bas, id, temps: t, reaction: r, depuis: r.duree + 0.5) == idle, "\(n) : réaction encore active après la durée")
            check(PersoAnimation.matrices(bas, id, temps: t, reaction: r, depuis: 0) == idle, "\(n) : la réaction ne part pas du repos")
            check(c.articulations(temps: 0).values.allSatisfy { $0.rotation == .zero && $0.translation == .zero && $0.extra == .identity }, "\(n) : clé 0 non nulle")
            // mouvement réel, continuité, pieds jamais sous le sol
            var amp: Float = 0, saut: Float = 0, sol: Float = 9
            var prec = PersoPose.appliquer(bas, idle)
            let pas: Float = 1 / 60
            var k: Float = pas
            while k <= r.duree + 1e-4 {
                let mats = PersoAnimation.matrices(bas, id, temps: t, reaction: r, depuis: k)
                check(mats.allSatisfy { $0.floats.allSatisfy(\.isFinite) }, "\(n) : matrices non finies à \(k)")
                let v = PersoPose.appliquer(bas, mats)
                for i in stride(from: 0, to: v.count, by: 8) {
                    saut = max(saut, pLength(PVec3(v[i] - prec[i], v[i + 1] - prec[i + 1], v[i + 2] - prec[i + 2])))
                }
                amp = max(amp, ecartMax(bas, idle, mats)); sol = min(sol, stride(from: 1, to: v.count, by: 8).map { v[$0] }.min() ?? 9)
                prec = v; k += pas
            }
            check(amp > 0.05, "\(n) : réaction presque immobile (\(amp))")
            check(saut < 0.12, "\(n) : à-coup de \(saut) en 1/60 s")
            check(sol > -0.035, "\(n) : un pied passe sous le sol (y = \(sol))")
            if id == .professeur {
                let e = c.articulations(temps: r.duree * 0.4)["jello"]?.extra ?? .identity
                check(e != .identity, "\(n) : le Jell-O ne tremble pas")
            }
            tableauAnim.append((id.fichier, r.rawValue, c.pistes.count, c.nombreCles, amp))
        }
        // Sam : sur le radeau plein, ni idle ni clignement (poids 0)
        if id == .sam {
            let sam = try SamRadeau(modele: try cat.modele(.sam, lod: .haut))
            check(sam.etat(cycle: 0.5, temps: PersoAnimation.clignements[0] + 5 * 1.37).matricesSam.allSatisfy { $0 == .identity }, "sam : clignement sur le radeau plein")
        }
    } catch { check(false, "animations \(id.fichier) : \(error)") }
}
// contrôles négatifs : les vérifications détectent bien des clips cassés
do {
    let c = PersoAnimation.clip(.ginger, .tetris)
    var p0 = c.pistes; p0[0] = PersoPiste(piece: p0[0].piece, cles: Array(p0[0].cles.dropLast()))
    check(!PersoClip(nom: "x", id: .ginger, duree: c.duree, boucle: false, pistes: p0).erreurs().isEmpty, "négatif : clé finale manquante non détectée")
    var p1 = c.pistes; var k1 = p1[1].cles; k1[k1.count - 1].rotation = PVec3(0.3, 0, 0); p1[1] = PersoPiste(piece: p1[1].piece, cles: k1)
    check(PersoClip(nom: "x", id: .ginger, duree: c.duree, boucle: false, pistes: p1).erreurs().contains { $0.contains("repos") }, "négatif : non-retour au repos non détecté")
    var p2 = c.pistes; var k2 = p2[2].cles; k2.swapAt(1, 2); p2[2] = PersoPiste(piece: p2[2].piece, cles: k2)
    check(PersoClip(nom: "x", id: .ginger, duree: c.duree, boucle: false, pistes: p2).erreurs().contains { $0.contains("triées") }, "négatif : clés non triées non détectées")
    let ci = PersoAnimation.clipRepos(.ginger)
    var p3 = ci.pistes; var k3 = p3[0].cles; k3[k3.count - 1].translation += PVec3(0, 0.05, 0); p3[0] = PersoPiste(piece: p3[0].piece, cles: k3)
    check(PersoClip(nom: "x", id: .ginger, duree: ci.duree, boucle: true, pistes: p3).erreurs().contains { $0.contains("boucle") }, "négatif : boucle ouverte non détectée")
    check(!PersoClip(nom: "x", id: .ginger, duree: 1, boucle: false, pistes: [PersoPiste(piece: "tete", cles: [PersoCle(t: 0), PersoCle(t: 1)])]).erreurs().isEmpty, "négatif : clip immobile non détecté")
} 

section("v3.2 : contrôles négatifs sur la v3.1 (les nouveaux tests doivent échouer sur l'ancienne version)")
let dossierV31: URL? = {
    if let i = args.firstIndex(of: "--v31"), i + 1 < args.count { return URL(fileURLWithPath: args[i + 1]) }
    let u = racine.deletingLastPathComponent().appendingPathComponent("v3.1/Resources")
    return fm.fileExists(atPath: u.appendingPathComponent("personnages/resume.json").path) ? u : nil
}()
if let d31 = dossierV31 {
    let cat31 = PersoCatalogue(dossier: d31)
    let r31 = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: d31.appendingPathComponent("personnages/resume.json")))) as? [String: Any]) ?? [:]
    check(r31["version"] == nil, "v3.1 : resume.json porte une version (inattendu)")
    var vus = 0
    for id in PersoID.allCases {
        guard let m31 = try? cat31.modele(id, lod: .haut), let m32 = try? cat.modele(id, lod: .haut) else { check(false, "v3.1 \(id.fichier) illisible"); continue }
        vus += 1
        if id != .sam {
            check(doigts(m31, "main_g") < 5 && doigts(m31, "main_d") < 5, "négatif v3.1 \(id.fichier) : doigts détectés (\(doigts(m31, "main_g")))")
            check(composantes(m32, "torse") > composantes(m31, "torse"), "\(id.fichier) : pas de coutures/bords ajoutés au torse (\(composantes(m31, "torse")) → \(composantes(m32, "torse")))")
            if let y = chevilles[id] {
                let cv31 = variationRayon(m31, "jambe_g_bas", y0: y + 0.05, y1: y + 0.12), cv32 = variationRayon(m32, "jambe_g_bas", y0: y + 0.05, y1: y + 0.12)
                check(cv31 < 0.10 && cv32 > cv31 * 1.8, "négatif v3.1 \(id.fichier) : plis du pantalon (\(cv31) → \(cv32))")
            }
        }
        check(traitsPresents(m31).isEmpty, "négatif v3.1 \(id.fichier) : traits du visage articulés présents")
        let d31 = ((r31["personnages"] as? [String: [String: Any]])?[id.fichier]?["details"]) as? [String: Any]
        check(d31 == nil, "négatif v3.1 \(id.fichier) : details présents")
        let c31 = (r31["personnages"] as? [String: [String: Any]])?[id.fichier]?["lod0"] as? [String: Any]
        check((c31?["triangles"] as? Int) != PersoComptes.personnages[id.fichier]!.haut, "négatif v3.1 \(id.fichier) : mêmes comptes que la v3.2")
        // les réactions v3.2 animent des pièces que la v3.1 n'a pas
        let manquantes = PersoAnimation.clip(id, .tetris).pieces.filter { m31.indexPiece($0) == nil }
        check(!manquantes.isEmpty, "négatif v3.1 \(id.fichier) : aucune pièce de visage manquante détectée")
    }
    print("  v3.1 (\(d31.path)) : \(vus) personnages comparés — doigts, visage, plis et details absents comme attendu")
} else {
    print("  v3.1 introuvable (dossier frère ../v3.1 ou --v31 <Resources>) : contrôles négatifs NON exécutés")
}

// ---------------------------------------------------------------- shader
section("Shader Metal")
let fichierShader = racine.appendingPathComponent("Shaders/PersonnagesV3.metal")
let texteShader = (try? String(contentsOf: fichierShader, encoding: .utf8)) ?? ""
check(texteShader.trimmingCharacters(in: .whitespacesAndNewlines) == PersoShaderSource.metal.trimmingCharacters(in: .whitespacesAndNewlines),
      "PersoShaderSource ≠ Shaders/PersonnagesV3.metal")
for f in [PersoShaderSource.fonctionsSommet, PersoShaderSource.fonctionFragment, PersoShaderSource.fonctionOmbre] {
    check(PersoShaderSource.metal.contains(" \(f)("), "fonction \(f) absente du shader")
}
check(PersoShaderSource.metal.filter { $0 == "{" }.count == PersoShaderSource.metal.filter { $0 == "}" }.count, "accolades déséquilibrées")
check(PersoShaderSource.metal.contains("[[attribute(2)]]") && PersoShaderSource.metal.contains("sampler smp [[sampler(0)]]"), "attributs uv / sampler")

// ---------------------------------------------------------------- plage
section("Scène de plage optionnelle")
var comptesPlage = (0, 0)
do {
    check(cat.plageDisponible, "plage indisponible")
    let base = try cat.plage(haute: false), haute = try cat.plage(haute: true)
    comptesPlage = (base.nombreTriangles, haute.nombreTriangles)
    verifierModele(base, "plage_base", uvUnite: false, ferme: false)
    verifierModele(haute, "plage_haute", uvUnite: false, ferme: false)
    check(haute.nombreTriangles >= 8 * base.nombreTriangles, "plage haute < 8× la base (\(haute.nombreTriangles) / \(base.nombreTriangles))")
    check(base.nombreTriangles == PersoComptes.plageBase && haute.nombreTriangles == PersoComptes.plageHaute, "comptes plage ≠ PersoComptes")
    check(haute.textures == ["plage_sable.png", "plage_eau.png", "plage_tronc.png", "plage_palme.png"], "textures plage \(haute.textures)")
    for t in haute.textures {
        let d = pngDimensions(ressources.appendingPathComponent("plage/\(t)"))
        check(d.map { $0 == (1024, 1024) } ?? false, "\(t) absente ou ≠ 1024²")
    }
    check(haute.pieces.allSatisfy { $0.texture < haute.textures.count }, "index de texture hors bornes")
    let sc = try PlageScene(modele: haute)
    let eau = haute.pieces[sc.pieceEau]
    check(eau.translucide && eau.texture == 1, "eau : drapeaux")
    let sable = haute.pieces[haute.indexPiece("sable")!]
    var haut = 0
    for s in sable.sommetDebut..<(sable.sommetDebut + sable.sommetNombre) where haute.normale(s).y > 0.3 { haut += 1 }
    check(Double(haut) / Double(sable.sommetNombre) > 0.95, "sable : normales non tournées vers le haut")
    check(haute.pieces.filter { $0.nom.hasPrefix("palmier") && $0.nom.hasSuffix("_tronc") }.count == 6, "6 palmiers attendus")
    var v = haute.sommets
    sc.vagues(temps: 1.7, dans: &v)
    var dy: Float = 0, hors = 0
    for s in eau.sommetDebut..<(eau.sommetDebut + eau.sommetNombre) {
        dy = max(dy, abs(v[s * 8 + 1] - PlageScene.niveauEau))
        if abs(pLength(PVec3(v[s * 8 + 3], v[s * 8 + 4], v[s * 8 + 5])) - 1) > 1e-3 { hors += 1 }
    }
    check(dy > 0.01 && dy < 0.15 && hors == 0, "vagues : amplitude \(dy), normales \(hors)")
    check(v[0..<(eau.sommetDebut * 8)] == haute.sommets[0..<(eau.sommetDebut * 8)], "vagues : sommets hors de l'eau modifiés")
    check(sc.matrices(temps: 3).allSatisfy { $0.floats.allSatisfy(\.isFinite) }, "palmiers : matrices")
} catch { check(false, "plage : \(error)") }

// ---------------------------------------------------------------- crédits
section("CREDITS.md")
let credits = (try? String(contentsOf: racine.appendingPathComponent("CREDITS.md"), encoding: .utf8)) ?? ""
for s in ["cotton_jersey", "knitted_fleece", "denim_fabric", "rough_linen", "crepe_satin", "brown_leather",
          "curly_teddy_natural", "Wicker004", "Leather026", "coast_sand_01", "palm_tree_bark",
          "eau-lac", "Leaf001", "CC0"] {
    check(credits.contains(s), "CREDITS.md ne cite pas \(s)")
}

// ---------------------------------------------------------------- bilan
print("\nTriangles — avant (plan initial) → LOD haut / moyen / bas :")
for (n, c, t) in tableau where t.count == 3 {
    print("  \(n.padding(toLength: 28, withPad: " ", startingAt: 0)) \(c.avant) → \(t[0]) (×\(String(format: "%.2f", c.facteurHaut))) / \(t[1]) / \(t[2])")
}
print("  plage : base \(comptesPlage.0) → haute \(comptesPlage.1) (×\(String(format: "%.2f", Double(comptesPlage.1) / Double(max(comptesPlage.0, 1)))))")
print("\nAnimations v3.2 (réaction : pistes / clés / amplitude max d'un sommet) :")
for (n, r, p, k, a) in tableauAnim { print("  \(n.padding(toLength: 28, withPad: " ", startingAt: 0)) \(r.padding(toLength: 7, withPad: " ", startingAt: 0)) \(p) pistes, \(k) clés, \(String(format: "%.3f", a))") }
print("\n\(verifs - echecs)/\(verifs) vérifications réussies")
exit(echecs == 0 ? 0 : 1)
