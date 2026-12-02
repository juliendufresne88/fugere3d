// VentTypes.swift — Tetris Gilligan · contrib/vegetation-vent
// Types du vent commun (direction + force + rafales) et de la végétation animée.
// Tous les symboles sont préfixés « Vent » / « vent ». Aucune dépendance à l'app : le pont est dans Integration/.
import simd

/// Réglages du vent (modifiables à chaud). Valeurs par défaut = celles de contrib/feuilles (FeuConfig.wind / gust).
struct VentReglages: Sendable, Equatable {
    /// Vent moyen par beau temps, repère monde, en m/s (même convention que FeuConfig.wind).
    var ventMoyen = SIMD3<Float>(3.2, 0, 1.0)
    /// Force des rafales 0…1 par beau temps (même convention que FeuConfig.gust).
    var rafales: Float = 0.7
    /// Multiplicateur de force au plus fort de la tempête : vitesse = |ventMoyen| × (1 + renfort × tempête).
    var renfort: Float = 2.6
    /// Rafales au plus fort de la tempête.
    var rafalesTempete: Float = 0.95
    /// Rotation du vent (radians, autour de Y) au plus fort de la tempête (le vent « tourne » un peu).
    var rotationTempete: Float = 0.35
    /// Constantes de temps (s) : montée et retombée de la tempête.
    var montee: Float = 0.8, retombee: Float = 3.0
    /// Fin de l'engloutissement (s d'histoire) et durée de l'accalmie qui suit.
    var finEngloutissement: Float = 37, accalmie: Float = 5
    /// Échelles visuelles (1 = réglage livré).
    var amplitudeArbres: Float = 1, amplitudeHerbes: Float = 1, flottementPalmes: Float = 1, fremissementFolioles: Float = 1
    /// Distance (m) au-delà de laquelle les touffes d'herbe disparaissent (fondu sur les 30 derniers %).
    var distanceHerbe: Float = 230
    /// Les buissons projettent une ombre (passe d'ombre de l'éclairage).
    var ombreBuissons = true
    /// false = végétation immobile (comparaison, débogage).
    var actif = true
}

/// Ce dont le vent a besoin à chaque image (rempli par Integration/VentApp.swift depuis GlobeFrame / StoryFrame).
struct VentEntrees: Sendable, Equatable {
    var temps: Float = 0          // horloge continue (s) — f.time dans l'app (comme contrib/feuilles)
    var tempsHistoire: Float = 0  // temps d'histoire (s) — StoryFrame.time
    var seisme: Float = 0         // StoryFrame.quake 0…1
    var eruption: Float = 0       // StoryFrame.eruption 0…1
    var enfoncement: Float = 0    // StoryFrame.sink (m, 0…330)
    var ile = true                // mode île (false : globe, rien à dessiner)
}

/// État calculé du vent, partageable avec d'autres modules (feuilles qui tombent, particules…).
struct VentEtat: Sendable, Equatable {
    var vitesse = SIMD3<Float>(3.2, 0, 1.0)   // m/s, repère monde
    var rafales: Float = 0.7                  // 0…1
    var tempete: Float = 0                    // 0 = beau temps, 1 = séisme + engloutissement
    var temps: Float = 0
    var seisme: Float = 0
    var force: Float { simd_length(vitesse) }
    var direction: SIMD3<Float> { force > 1e-5 ? vitesse / force : SIMD3(1, 0, 0) }
    /// Pour contrib/feuilles : `cfg.wind = e.vitesse ; cfg.gust = e.rafales` (ou float4 wind = versFeuillesGPU()).
    func versFeuilles() -> (wind: SIMD3<Float>, gust: Float) { (vitesse, rafales) }
    func versFeuillesGPU() -> SIMD4<Float> { SIMD4(vitesse, rafales) }
}

/// Uniformes GPU (struct VentU côté Metal), 64 octets, tampon de sommets n° 6.
struct VentGPUUniforms: Sendable, Equatable {
    var vent = SIMD4<Float>(3.2, 0, 1.0, 0.7)        // xyz vent m/s, w rafales 0…1 (= float4 wind de contrib/feuilles)
    var temps = SIMD4<Float>(0, 0, 1, 1)             // temps, séisme, amplitude arbres, amplitude herbes
    var params = SIMD4<Float>(1, 1, 230, 1)          // flottement palmes, frémissement folioles, distance herbe, actif
    var extra = SIMD4<Float>(0, 0, 0, 0)             // tempête, réservé
}

/// Un arbre (cocotier) dont les sommets occupent [debut, debut + nombre) dans un tampon de sommets de l'app.
struct VentArbre: Sendable, Equatable {
    var debut: Int
    var nombre: Int
    var base: SIMD3<Float>
    var hauteur: Float
    var inclinaison: SIMD3<Float>
    var echelle: Float = 1
    var graine: Int
}

/// Une touffe d'herbe ou un buisson (instance). pos : repère de l'île ; echelle en m.
struct VentPlante: Sendable, Equatable {
    enum Genre: Int, Sendable { case herbe = 0, buisson = 1 }
    var pos: SIMD3<Float>
    var echelle: Float
    var lacet: Float
    var phase: Float
    var genre: Genre
    var teinte: Float
    /// Format GPU (struct VentInst côté Metal) : deux float4.
    var gpu: (SIMD4<Float>, SIMD4<Float>) { (SIMD4(pos, echelle), SIMD4(lacet, phase, Float(genre.rawValue), teinte)) }
}

/// Zone de semis de végétation (repère de l'île, plan XZ).
struct VentZone: Sendable, Equatable {
    var centre: SIMD2<Float>
    var rayon: Float
    var herbes: Int
    var buissons: Int
}
