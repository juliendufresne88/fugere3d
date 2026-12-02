// VentApp.swift — pont entre le module vent et l'app (GlobeFrame, GlobeIslandModel, StLayout).
// À copier dans macos/Sources/BlocFugeur3D/VegetationVent/ avec Sources/*.swift (voir README).
import Metal
import simd

extension VentEntrees {
    /// Entrées du vent pour une image de l'app.
    init(frame f: GlobeFrame) {
        self.init()
        temps = f.time                 // même horloge que contrib/feuilles (rafales synchronisées)
        ile = f.mode == .island
        if let st = f.story {
            tempsHistoire = st.time
            seisme = st.quake
            eruption = st.eruption
            enfoncement = st.sink
        }
    }
}

enum VentApp {
    /// Bébé cocotier du banc de sable : mêmes paramètres que GlobeRenderer.protoRange(.babyPalm).
    static func arbresProtos(bebeCocotier r: (start: Int, count: Int)?) -> [VentArbre] {
        guard let r else { return [] }
        return [VentArbre(debut: r.start, nombre: r.count, base: SIMD3(0, -0.1, 0), hauteur: 0.55,
                          inclinaison: SIMD3(0.08, 0, 0.03), echelle: 0.13, graine: 7)]
    }

    /// Zones de semis : prairie derrière la plage des naufragés, abords de la cabane, toute l'île (clairsemé).
    static func zones(island: GlobeIslandModel, layout L: StLayout) -> [VentZone] {
        let plage = SIMD2(L.beach.x, L.beach.z) - SIMD2(L.f.x, L.f.z) * 55
        return [VentZone(centre: plage, rayon: 115, herbes: 6000, buissons: 150),
                VentZone(centre: SIMD2(L.hut.x, L.hut.z), rayon: 50, herbes: 1400, buissons: 40),
                VentZone(centre: SIMD2(L.center.x, L.center.z), rayon: 460, herbes: 2400, buissons: 170)]
    }

    static func plantes(island: GlobeIslandModel, layout L: StLayout) -> [VentPlante] {
        var ex: [(SIMD2<Float>, Float)] = [(SIMD2(L.hut.x, L.hut.z), 8),
                                           (SIMD2(L.crater.x, L.crater.z), 60),
                                           (SIMD2(island.wfBottom.x, island.wfBottom.z), 22)]
        for p in island.palmSpecs { ex.append((SIMD2(p.base.x, p.base.z), 0.9)) }
        return VentModele.semer(zones: zones(island: island, layout: L), exclusions: ex, graine: 11) { x, z in island.heightAt(x, z) }
    }
}

extension VentGPU {
    /// Construit le vent de l'île (herbes + buissons semés sur le relief).
    convenience init(device: MTLDevice, library: MTLLibrary, island: GlobeIslandModel, layout: StLayout,
                     reglages: VentReglages = VentReglages()) throws {
        try self.init(device: device, library: library, plantes: VentApp.plantes(island: island, layout: layout), reglages: reglages)
    }
}
