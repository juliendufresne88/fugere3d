// EclairageTypes.swift — Tetris Gilligan · module éclairage et ombres de l'île et du radeau.
// Types publics du module. Tous les symboles commencent par « Ecl » / « ecl » pour éviter
// les collisions avec l'app (Globe*, g*, St*, Engl*, Perso*, Gag*, Tg*).
import simd

/// Ce que l'app donne au module à chaque image (rien d'autre n'est lu).
struct EclEntrees: Sendable {
    /// Direction VERS le soleil (repère monde), comme `GlobeFrame.sunDir`.
    var soleilDir = simd_normalize(SIMD3<Float>(0.3, 0.7, 0.2))
    /// Caméra : œil et point visé (`GlobeFrame.eye` / `.target`). Le centre des ombres suit le point visé.
    var oeil = SIMD3<Float>(0, 20, 40)
    var vise = SIMD3<Float>(0, 0, 0)
    /// Temps d'histoire (s) : seulement pour le scintillement de la lave.
    var temps: Float = 0
    /// `fx.flashIntensity` de contrib/particules (EngloutissementFX), 0 hors éclair.
    var eclair: Float = 0
    /// `fx.lavaGlow` de contrib/particules (EngloutissementFX), 0…1.
    var lueurLave: Float = 0
    /// `StoryFrame.quake` et `.eruption` (0…1).
    var seisme: Float = 0
    var eruption: Float = 0
    /// Cratère dans le repère de l'île (`StLayout.crater`) et matrice de l'île (`StoryFrame.islandModel`).
    var cratere = SIMD3<Float>(0, 250, 0)
    var ile = matrix_identity_float4x4
    init() {}
}

/// Niveaux de qualité des ombres (budget 60 i/s, voir README).
enum EclQualite: Int, Sendable, CaseIterable {
    case basse = 0, moyenne = 1, haute = 2
    /// Côté de la shadow map (texels).
    var tailleCarte: Int { [1024, 2048, 2048][rawValue] }
    /// Nombre d'échantillons du filtre doux (chacun = 4 comparaisons matérielles).
    var echantillons: Int { [4, 8, 12][rawValue] }
}

/// Réglages artistiques et techniques. Toutes les valeurs ont un défaut raisonnable.
struct EclReglages: Sendable {
    var qualite: EclQualite = .moyenne
    // --- ombres du soleil (UNE seule lumière projette des ombres)
    /// Rayon (m) de la zone ombrée autour du point visé : distance caméra × facteur, borné.
    var rayonOmbreMin: Float = 14
    var rayonOmbreMax: Float = 110
    var rayonOmbreFacteur: Float = 0.9
    /// Pas d'arrondi du rayon (m) : évite le scintillement des ombres quand la caméra zoome.
    var rayonOmbrePas: Float = 4
    /// Profondeur (m) couverte de part et d'autre du centre, le long du rayon du soleil.
    var profondeurOmbre: Float = 400
    /// Force des ombres (0 = aucune, 1 = noir hors lumière du ciel). 0,8 : ciel tropical très lumineux.
    var forceOmbre: Float = 0.8
    /// Biais : décalage le long de la normale (en texels) et biais de profondeur (passe d'ombre).
    var biaisNormale: Float = 1.6
    var biaisPente: Float = 2.0
    var biaisConstant: Float = 0.0001
    /// Rayon du flou de pénombre (texels).
    var penombre: Float = 1.4
    // --- soleil tropical
    var couleurSoleil = SIMD3<Float>(1.0, 0.95, 0.85)
    /// Le soleil baisse sous le panache de cendres (fraction perdue à éruption = 1).
    var voileCendres: Float = 0.35
    // --- ciel et ambiance (hémisphère ciel / sable)
    var couleurCiel = SIMD3<Float>(0.45, 0.60, 0.85)
    var couleurSol = SIMD3<Float>(0.32, 0.27, 0.20)
    var forceAmbiance: Float = 0.30
    /// Teinte de l'ambiance du ciel pendant l'éruption (rouge-brun de cendres).
    var cielEruption = SIMD3<Float>(0.55, 0.30, 0.22)
    /// Couleur des cendres mélangée au ciel visible (et part du mélange à éruption = 1), assombrissement.
    var couleurCendres = SIMD3<Float>(0.80, 0.68, 0.58)
    var melangeCendres: Float = 0.6
    var assombrissementCendres: Float = 0.3
    /// Part du flash d'éclair ajoutée au ciel.
    var eclairCiel: Float = 0.12
    // --- lave (lumière ponctuelle sans ombre)
    var couleurLave = SIMD3<Float>(1.0, 0.36, 0.08)
    var intensiteLave: Float = 3.0
    /// Distance (m) où la lueur tombe à moitié, et portée max (fondu à zéro).
    var demiPorteeLave: Float = 180
    var porteeLave: Float = 1400
    var hauteurLave: Float = 25
    // --- éclairs (lumière directionnelle sans ombre, bleutée)
    var couleurEclair = SIMD3<Float>(0.78, 0.86, 1.15)
    var intensiteEclair: Float = 2.6
    /// Part de l'éclair gardée dans `u.sunDir.w` pour les shaders non modifiés (eau, chute, brume).
    var eclairDansSoleil: Float = 0.5
    /// Position des éclairs par rapport au cratère (repère île), comme l'émetteur `.eclairs` de GilliganStoryFX.
    var decalageEclair = SIMD3<Float>(30, 150, 10)
    init() {}
}

/// Résultat d'une image : tout ce dont le GPU a besoin.
struct EclEtat: Sendable {
    var soleilDir = SIMD3<Float>(0, 1, 0)
    var soleilCouleur = SIMD3<Float>(1, 1, 1)
    var forceOmbre: Float = 0.8
    var cielHaut = SIMD3<Float>(0.45, 0.6, 0.85)
    var cielBas = SIMD3<Float>(0.32, 0.27, 0.2)
    var forceAmbiance: Float = 0.3
    var lavePos = SIMD3<Float>(0, 0, 0)
    var laveCouleur = SIMD3<Float>(0, 0, 0)       // déjà multipliée par l'intensité
    var eclairDir = SIMD3<Float>(0, 1, 0)
    var eclairCouleur = SIMD3<Float>(0, 0, 0)     // déjà multipliée par l'intensité
    /// Facteur à appliquer à `u.sunDir.w` dans l'app (remplace `1 + 1.4 * flashIntensity`).
    var facteurSoleilApp: Float = 1
    /// Ombres : matrice lumière (vue × projection orthographique), centre et rayon de la zone.
    var lumiereVP = matrix_identity_float4x4
    var centreOmbre = SIMD3<Float>(0, 0, 0)
    var rayonOmbre: Float = 30
    var tailleTexel: Float = 0                    // m par texel
    var tailleCarte = 2048
    var echantillons = 8
    var assombrCiel: Float = 0                    // 0…1 : cendres
    var teinteCiel = SIMD3<Float>(1, 1, 1)        // couleur des cendres
    var melangeCiel: Float = 0                    // 0…1 : part des cendres dans le ciel
    var eclairCiel: Float = 0.12
}

/// Copie exacte de `struct EclU` du shader (1 matrice + 12 float4 : 256 octets).
struct EclGPUUniforms: Sendable {
    var lumiereVP = matrix_identity_float4x4
    var soleil = SIMD4<Float>(0, 1, 0, 0)          // dir (vers le soleil), force des ombres
    var soleilCouleur = SIMD4<Float>(1, 1, 1, 0)   // rgb, -
    var cielHaut = SIMD4<Float>(0, 0, 0, 0)        // rgb, force de l'ambiance
    var cielBas = SIMD4<Float>(0, 0, 0, 0)         // rgb, assombrissement du ciel (cendres)
    var lave = SIMD4<Float>(0, 0, 0, 1)            // position monde, demi-portée (m)
    var laveCouleur = SIMD4<Float>(0, 0, 0, 1)     // rgb × intensité, portée max (m)
    var eclair = SIMD4<Float>(0, 1, 0, 0)          // direction, intensité totale (pour le ciel)
    var eclairCouleur = SIMD4<Float>(0, 0, 0, 0)   // rgb × intensité, part du flash dans le ciel
    var ombre = SIMD4<Float>(0, 0, 0, 0)           // taille texel (m), biais normale (texels), biais constant, pénombre (texels)
    var ombreZone = SIMD4<Float>(0, 0, 0, 0)       // centre, rayon
    var ombreCarte = SIMD4<Float>(0, 0, 0, 0)      // 1/taille, nb échantillons, -, -
    var teinteCiel = SIMD4<Float>(1, 1, 1, 0)      // couleur des cendres, part du mélange
    init() {}
}
