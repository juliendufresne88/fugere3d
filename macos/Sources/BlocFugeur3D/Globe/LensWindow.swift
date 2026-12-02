// Correctif durée lentille (contrib/camera-gags-3d/v3/correctif-duree-lentille.patch).
// Temps lentille (gags 2D et 3D) en fonction du temps d'histoire s. Les durées de l'histoire ne changent pas (57 s).
//  - fenêtre 1, vol stationnaire (inchangée) : s 10 → 20 donne lentille 0 → 10 (pigeon … vitesse) ;
//  - fenêtre 2, tambours : chaque coup de la fête (s = 37,4 + 0,7 i, sons « fete-percussion ») tombe sur le
//    coup i du gag (lentille 20,0 … 22,8), puis le fracas à 1:1 jusqu'à 23,05 (début du gag suivant) ;
//  - fenêtre 3, ailes / sable / noir : coup de fesses (s = 54,2) sur l'impact 23,9, sable (55,1) sur 25,75,
//    fondu (56,0) sur 26,0, fin de l'histoire (57,0) sur 27,0 ; début 0,85 s avant le coup, à 1:1.
// Entre deux points d'ancrage : interpolation linéaire. Hors fenêtre : nil (aucun gag dessiné).
// Valeurs recopiées de StoryTimeline (GilliganStory.swift) et de GagSchedule / G3DSchedule : à garder synchronisées.

enum LensWindow {
    /// Une fenêtre = points d'ancrage (temps d'histoire, temps lentille), croissants dans les deux colonnes.
    static let windows: [[(s: Float, lens: Float)]] = [
        [(10.0, 0.0), (20.0, 10.0)],
        (0..<8).map { (37.4 + Float($0) * 0.7, drumHits[$0]) } + [(42.55, 23.05)],
        [(53.35, 23.05), (54.2, 23.9), (55.1, 25.75), (56.0, 26.0), (57.0, 27.0)],
    ]
    static let drumHits: [Float] = [20.0, 20.6, 21.2, 21.6, 22.0, 22.3, 22.6, 22.8]
    /// Fin de l'histoire (StoryTimeline.total) : la dernière fenêtre inclut cet instant (noir complet sur la dernière image).
    static let storyEnd: Float = 57.0

    static func lensTime(story s: Float) -> Float? {
        for w in windows {
            guard let first = w.first, let last = w.last else { continue }
            let inside = s >= first.s && (s < last.s || (last.s >= storyEnd && s <= last.s))
            if !inside { continue }
            var i = 0
            while i + 2 < w.count && s >= w[i + 1].s { i += 1 }
            let a = w[i], b = w[i + 1]
            let k = (s - a.s) / max(b.s - a.s, 1e-6)
            return a.lens + (b.lens - a.lens) * min(max(k, 0), 1)
        }
        return nil
    }
}
