// EclairageModele.swift — calculs CPU purs (testables sans GPU) : soleil, ciel, lave, éclairs,
// et matrice de la shadow map (orthographique, stabilisée au texel près).
import simd

enum EclModele {
    /// Calcule l'état d'éclairage d'une image. Fonction pure.
    static func calculer(_ e: EclEntrees, _ r: EclReglages) -> EclEtat {
        var s = EclEtat()
        let erupt = eclSat(e.eruption)
        let lave = eclSat(e.lueurLave)
        let flash = max(e.eclair, 0)
        let sd = simd_length(e.soleilDir) > 1e-6 ? simd_normalize(e.soleilDir) : SIMD3<Float>(0, 1, 0)
        s.soleilDir = sd
        // Soleil tropical, voilé par les cendres pendant l'éruption.
        s.soleilCouleur = r.couleurSoleil * (1 - r.voileCendres * erupt)
        s.forceOmbre = eclSat(r.forceOmbre * (1 - 0.3 * erupt))
        // Ciel : hémisphère bleu / sable ; vire au brun-rouge sous les cendres, la lave rougit le bas.
        s.cielHaut = eclMix(r.couleurCiel, r.cielEruption, 0.6 * erupt)
        s.cielBas = r.couleurSol + r.couleurLave * (0.10 * lave)
        s.forceAmbiance = r.forceAmbiance * (1 - 0.15 * erupt)
        s.assombrCiel = r.assombrissementCendres * erupt
        s.teinteCiel = r.couleurCendres
        s.melangeCiel = r.melangeCendres * erupt
        s.eclairCiel = r.eclairCiel
        // Lave : lumière ponctuelle au-dessus du cratère, qui suit l'île (bascule, enfoncement).
        let c4 = e.ile * SIMD4<Float>(e.cratere.x, e.cratere.y + r.hauteurLave, e.cratere.z, 1)
        s.lavePos = SIMD3(c4.x, c4.y, c4.z)
        s.laveCouleur = r.couleurLave * (r.intensiteLave * lave * scintillement(e.temps, seisme: e.seisme))
        // Éclairs : lumière directionnelle venant de la zone des éclairs au-dessus du volcan.
        let b4 = e.ile * SIMD4<Float>(e.cratere.x + r.decalageEclair.x, e.cratere.y + r.decalageEclair.y, e.cratere.z + r.decalageEclair.z, 1)
        var bd = SIMD3<Float>(b4.x, b4.y, b4.z) - e.vise
        if simd_length(bd) < 1e-3 { bd = SIMD3(0, 1, 0) }
        bd = simd_normalize(bd)
        if bd.y < 0.35 { bd = simd_normalize(SIMD3(bd.x, 0.35, bd.z)) }   // toujours d'en haut
        s.eclairDir = bd
        s.eclairCouleur = r.couleurEclair * (r.intensiteEclair * flash)
        s.facteurSoleilApp = 1 + r.eclairDansSoleil * flash
        // Ombres.
        let q = r.qualite
        s.tailleCarte = q.tailleCarte
        s.echantillons = q.echantillons
        let dist = simd_length(e.oeil - e.vise)
        var rayon = min(max(dist * r.rayonOmbreFacteur, r.rayonOmbreMin), r.rayonOmbreMax)
        rayon = (rayon / r.rayonOmbrePas).rounded(.up) * r.rayonOmbrePas
        let m = matriceOmbre(soleil: sd, centre: e.vise, rayon: rayon, profondeur: r.profondeurOmbre, taille: q.tailleCarte)
        s.lumiereVP = m.vp
        s.centreOmbre = m.centre
        s.rayonOmbre = rayon
        s.tailleTexel = 2 * rayon / Float(q.tailleCarte)
        return s
    }

    /// Scintillement lent de la lave (0,75…1,15), plus nerveux pendant le séisme. Déterministe.
    static func scintillement(_ t: Float, seisme: Float) -> Float {
        let a = sin(t * 2.3) * 0.5 + sin(t * 5.7 + 1.3) * 0.3 + sin(t * 13.1 + 0.4) * 0.2
        let k = 0.10 + 0.08 * eclSat(seisme)
        return 0.95 + k * a
    }

    /// Vue (rotation seule) du soleil : regarde dans la direction -soleil.
    static func vueSoleil(_ soleil: SIMD3<Float>) -> simd_float4x4 {
        let f = -simd_normalize(soleil)
        var up = SIMD3<Float>(0, 1, 0)
        if abs(simd_dot(f, up)) > 0.99 { up = SIMD3(1, 0, 0) }
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)
        return simd_float4x4(columns: (SIMD4(s.x, u.x, -f.x, 0), SIMD4(s.y, u.y, -f.y, 0), SIMD4(s.z, u.z, -f.z, 0), SIMD4(0, 0, 0, 1)))
    }

    /// Orthographique main droite, profondeur Metal 0…1. Bornes en repère vue (la caméra regarde vers -z).
    static func ortho(gauche l: Float, droite r: Float, bas b: Float, haut t: Float, proche n: Float, loin f: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(2 / (r - l), 0, 0, 0), SIMD4(0, 2 / (t - b), 0, 0), SIMD4(0, 0, -1 / (f - n), 0),
                                SIMD4(-(r + l) / (r - l), -(t + b) / (t - b), -n / (f - n), 1)))
    }

    /// Matrice vue × projection de la shadow map, centre arrondi au texel (les ombres ne « nagent » pas
    /// quand la caméra bouge). Retourne aussi le centre réellement utilisé (monde).
    static func matriceOmbre(soleil: SIMD3<Float>, centre: SIMD3<Float>, rayon: Float, profondeur: Float, taille: Int) -> (vp: simd_float4x4, centre: SIMD3<Float>) {
        let v = vueSoleil(soleil)
        let c = v * SIMD4<Float>(centre, 1)
        let texel = 2 * rayon / Float(taille)
        let cx = (c.x / texel).rounded() * texel, cy = (c.y / texel).rounded() * texel
        let p = ortho(gauche: cx - rayon, droite: cx + rayon, bas: cy - rayon, haut: cy + rayon,
                      proche: -c.z - profondeur, loin: -c.z + profondeur)
        let back = v.inverse * SIMD4<Float>(cx, cy, c.z, 1)
        return (p * v, SIMD3(back.x, back.y, back.z))
    }

    /// Emballe l'état pour le GPU (struct EclU).
    static func uniformes(_ s: EclEtat, _ r: EclReglages) -> EclGPUUniforms {
        var g = EclGPUUniforms()
        g.lumiereVP = s.lumiereVP
        g.soleil = SIMD4(s.soleilDir, s.forceOmbre)
        g.soleilCouleur = SIMD4(s.soleilCouleur, 0)
        g.cielHaut = SIMD4(s.cielHaut, s.forceAmbiance)
        g.cielBas = SIMD4(s.cielBas, s.assombrCiel)
        g.lave = SIMD4(s.lavePos, r.demiPorteeLave)
        g.laveCouleur = SIMD4(s.laveCouleur, r.porteeLave)
        g.eclair = SIMD4(s.eclairDir, simd_reduce_max(s.eclairCouleur))
        g.eclairCouleur = SIMD4(s.eclairCouleur, s.eclairCiel)
        g.ombre = SIMD4(s.tailleTexel, r.biaisNormale, r.biaisConstant, r.penombre)
        g.ombreZone = SIMD4(s.centreOmbre, s.rayonOmbre)
        g.ombreCarte = SIMD4(1 / Float(s.tailleCarte), Float(s.echantillons), 0, 0)
        g.teinteCiel = SIMD4(s.teinteCiel, s.melangeCiel)
        return g
    }

    /// Atténuation de la lave telle que calculée dans le shader (pour les tests et le réglage).
    static func attenuationLave(distance d: Float, demiPortee h: Float, portee p: Float) -> Float {
        let w = eclSat(1 - (d / p) * (d / p))
        return w * w / (1 + (d / h) * (d / h))
    }
}

@inline(__always) func eclSat(_ x: Float) -> Float { min(max(x, 0), 1) }
@inline(__always) func eclMix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
