// Tests de la chronologie du jalon D (sans Metal) : GilliganStory + GlobeDirector.
import Foundation
import simd
import Metal

nonisolated(unsafe) var ok = 0, ko = 0
func check(_ c: Bool, _ msg: String) {
    if c { ok += 1; print("  OK     \(msg)") } else { ko += 1; print("  ÉCHEC  \(msg)") }
}
func finite(_ v: SIMD3<Float>) -> Bool { v.x.isFinite && v.y.isFinite && v.z.isFinite }

@MainActor func run() {
    // 0. personnages v2 : ancres du radeau-Sam (SamRadeau, LOD haut) — fournies à l'histoire comme dans l'app
    let pdir = ProcessInfo.processInfo.environment["TG_PERSO_DIR"] ?? "macos/personnages-v3-assets"
    let cat = PersoCatalogue(dossier: URL(fileURLWithPath: pdir))
    if let m = try? cat.modele(.sam, lod: .haut), let r = try? SamRadeau(modele: m) {
        for a in r.ancres(progression: 1) { GilliganStory.raftAnchors[a.passager] = float4x4(columns: (a.repere.c0, a.repere.c1, a.repere.c2, a.repere.c3)) }
        check(GilliganStory.raftAnchors.count == 5, "v3 : 5 ancres de passagers lues sur le radeau-Sam (\(m.nombreTriangles) triangles en LOD haut)")
        // morph continu : saut maximal d'un sommet par pas de 1/200 entre toucan et radeau (LOD bas pour aller vite)
        if let mb = try? cat.modele(.sam, lod: .bas), let rb = try? SamRadeau(modele: mb) {
            var prev = rb.sommets(progression: 0), jump: Float = 0
            for k in 1...200 {
                let v = rb.sommets(progression: Float(k) / 200)
                var i = 0; while i < v.count { jump = max(jump, abs(v[i] - prev[i]) + abs(v[i+1] - prev[i+1]) + abs(v[i+2] - prev[i+2])); i += 8 }
                prev = v
            }
            check(jump < 0.08, "v3 : morph toucan → radeau continu (saut max \(jump) par pas de 1/200)")
        }
        for id in PersoID.allCases {
            let ok = PersoLOD.allCases.allSatisfy { (try? cat.modele(id, lod: $0)) != nil }
            check(ok, "v3 : \(id.rawValue) — 3 LOD chargés")
        }
    } else {
        check(false, "v3 : personnages introuvables dans \(pdir)")
    }

    let island = GlobeIslandModel.make()
    let L = StLayout.make(island: island)
    print("Disposition : plage \(L.beach), large \(L.f), banc \(L.patch), cratère \(L.crater)")
    check(L.beach.y > 0 && L.beach.y < 2.5, "plage au ras de l'eau (y = \(L.beach.y))")
    check(GlobeIslandModel.natural(L.crater.x, L.crater.z) > 150, "volcan : sommet > 150 m (\(GlobeIslandModel.natural(L.crater.x + 30, L.crater.z)))")
    check(GlobeIslandModel.natural(GlobeIslandModel.volcanoCenter.x, GlobeIslandModel.volcanoCenter.y) < GlobeIslandModel.natural(L.crater.x + 30, L.crater.z), "volcan : cratère creux au centre")
    check(simd_length(SIMD2(L.waterfall.x, L.waterfall.z) - SIMD2(L.beach.x, L.beach.z)) < 450, "la chute d'eau est sur la même île que la plage des naufragés")
    check(!island.palmSpecs.isEmpty && island.palmVertices.isEmpty, "cocotiers : \(island.palmSpecs.count) emplacements, plus de triangles plats")

    // 1. phases
    let expect: [(Float, StoryPhase)] = [(0, .arrival), (10, .hover), (20, .beach), (23, .quake), (37, .raftOrbit), (43, .disembark), (48, .samOrbit), (53, .buttBonk), (56, .fadeOut), (57, .finished)]
    check(expect.allSatisfy { StoryTimeline.phase(at: $0.0) == $0.1 }, "ordre des phases : arrivée → gags → plage → séisme/sauvetage → 360 radeau → débarquement → 360 Sam → coup de fesses → noir")
    check(StoryTimeline.total == 57, "durée de l'histoire 57 s")

    // 2. caméra continue
    var prev = GilliganStory.frame(s: 0, layout: L)
    var maxStep: Float = 0, atS: Float = 0, allFinite = true, maxRot: Float = 0
    var s: Float = 1.0 / 120
    while s <= 57 {
        let f = GilliganStory.frame(s: s, layout: L)
        if !finite(f.eye) || !finite(f.target) || !finite(f.up) { allFinite = false }
        let d = simd_length(f.eye - prev.eye)
        if d > maxStep { maxStep = d; atS = s }
        let a = acos(min(1, max(-1, simd_dot(simd_normalize(f.target - f.eye), simd_normalize(prev.target - prev.eye)))))
        if s < 54.1 || s > 55.3 { maxRot = max(maxRot, a) }
        prev = f
        s += 1.0 / 120
    }
    check(allFinite, "caméra : toutes les poses finies")
    check(maxStep < 3.5, "caméra continue : plus grand déplacement en 1/120 s = \(String(format: "%.2f", maxStep)) m (à t=\(String(format: "%.2f", atS)))")
    check(maxRot < 0.12, "caméra continue : plus grande rotation de visée en 1/120 s = \(String(format: "%.3f", maxRot)) rad (hors choc)")

    // 3. fondus : blanc seulement en sortie de nuage, noir seulement à la fin
    var blackBefore56 = false
    s = 0
    while s < 56 { let f = GilliganStory.frame(s: s, layout: L); if !f.fadeWhite && f.fade > 0.01 { blackBefore56 = true }; s += 0.05 }
    check(!blackBefore56, "aucun fondu au noir avant 56 s (pas de coupe)")
    check(GilliganStory.frame(s: 56.99, layout: L).fade > 0.95, "noir final avant la grille")

    // 4. engloutissement
    let top = SIMD3<Float>(L.crater.x + 30, GlobeIslandModel.natural(L.crater.x + 30, L.crater.z), L.crater.z)
    check(stPoint(GilliganStory.frame(s: 22, layout: L).islandModel, L.beach).y > 0, "avant le séisme, la plage est hors de l'eau")
    check(stPoint(GilliganStory.frame(s: 37, layout: L).islandModel, top).y < -10, "à 37 s, même le sommet du volcan est sous la mer (\(stPoint(GilliganStory.frame(s: 37, layout: L).islandModel, top).y) m)")
    var mono = true; var last: Float = -1
    s = 23; while s <= 37 { let k = GilliganStory.sinkAmount(s); if k < last { mono = false }; last = k; s += 0.1 }
    check(mono, "l'enfoncement ne fait que progresser")
    check(GilliganStory.frame(s: 23.5, layout: L).quake > 0.9 && GilliganStory.frame(s: 23.5, layout: L).eruption > 0, "séisme + éruption dès 23 s")

    // 5. sauvetage PENDANT l'engloutissement
    let f30 = GilliganStory.frame(s: 30, layout: L)
    check(f30.sink > 1 && f30.sink < 300, "à 30 s l'île est en train de s'enfoncer (\(f30.sink) m)")
    check(f30.samMorph > 0.99, "à 30 s Sam est étiré en radeau")
    check(f30.castaways.allSatisfy { simd_length(SIMD2($0.x - f30.raftPos.x, $0.z - f30.raftPos.z)) < 2.6 && $0.y > 0.1 }, "à 30 s les 5 naufragés sont sur le radeau, au-dessus de l'eau")
    let f26 = GilliganStory.frame(s: 25.9, layout: L)
    check(f26.castaways.allSatisfy { simd_length($0 - stPoint(f26.islandModel, $0)) < 50 }, "avant les sauts, les naufragés sont sur la plage")

    // 6. 360 autour du radeau
    func sweep(_ a: Float, _ b: Float, _ center: (StoryFrame) -> SIMD3<Float>) -> Float {
        var tot: Float = 0, s = a
        var p = GilliganStory.frame(s: s, layout: L)
        var ang = atan2(p.eye.x - center(p).x, p.eye.z - center(p).z)
        while s < b { s += 0.02; p = GilliganStory.frame(s: s, layout: L)
            let a2 = atan2(p.eye.x - center(p).x, p.eye.z - center(p).z)
            var d = a2 - ang; while d > .pi { d -= 2 * .pi }; while d < -.pi { d += 2 * .pi }
            tot += d; ang = a2 }
        return abs(tot)
    }
    let sw1 = sweep(37.6, 43, { $0.raftPos })
    check(sw1 > 1.85 * .pi, "360° autour du radeau (\(String(format: "%.0f", sw1 * 180 / .pi))°)")
    // 7. débarquement
    let f48 = GilliganStory.frame(s: 48.1, layout: L)
    let spots = GilliganStory.patchSpots(L)
    check(zip(f48.castaways, spots).allSatisfy { simd_length($0 - $1) < 0.01 } && spots.allSatisfy { $0.y > 0.0 && abs($0.y - GilliganStory.onPatch($0, L).y) < 0.001 }, "à 48 s les naufragés ont les pieds posés sur le banc de sable (plus de lévitation)")
    check(GilliganStory.patchLift(40) == 0, "le banc de sable (bébé cocotier) reste hors de l'eau")
    // 8. Sam redevient toucan + 360
    check(GilliganStory.samMorph(51) == 0 && simd_length(GilliganStory.frame(s: 51, layout: L).samPos - L.samSpot) < 0.01, "Sam redevenu toucan debout sur le banc à 51 s")
    let sw2 = sweep(48.8, 53, { $0.samPos })
    check(sw2 > 1.8 * .pi, "360° vers Sam (\(String(format: "%.0f", sw2 * 180 / .pi))°)")
    // 9. coup de fesses
    let fb = GilliganStory.frame(s: StoryTimeline.bonk - 0.01, layout: L)
    let butt = fb.samPos + SIMD3(0, 0.55, 0) + L.f * 0.32
    check(simd_length(fb.eye - butt) < 0.45, "la caméra touche les fesses de Sam à \(StoryTimeline.bonk) s (\(simd_length(fb.eye - butt)) m)")
    let fs = GilliganStory.frame(s: 55.5, layout: L)
    check(fs.eye.y < fs.samPos.y + 0.35 && abs(fs.roll) > 1, "puis la caméra tombe couchée dans le sable")
    // 10. sons
    check(StoryTimeline.cues.map(\.time) == StoryTimeline.cues.map(\.time).sorted(), "cues triées (\(StoryTimeline.cues.count))")
    check(StoryTimeline.cues.filter { $0.hook == "camera-coup" && $0.time == StoryTimeline.bonk }.count == 1, "un seul son de coup à \(StoryTimeline.bonk) s")
    check(StoryTimeline.sfx.map(\.time) == StoryTimeline.sfx.map(\.time).sorted(), "sons contrib/audio triés (\(StoryTimeline.sfx.count))")
    check(StoryTimeline.sfx.contains { if case .trigger(.cameraButtKick, _) = $0.action { return $0.time == StoryTimeline.bonk }; return false }, "cameraButtKick au coup de fesses")
    // 11. lentille
    check(GilliganStory.frame(s: 9.9, layout: L).lensTime == nil && GilliganStory.frame(s: 12, layout: L).lensTime == 2 && GilliganStory.frame(s: 20.1, layout: L).lensTime == nil, "gags de lentille seulement pendant le vol stationnaire (10–20 s)")
    // 12. personnages
    let f40 = GilliganStory.frame(s: 40, layout: L)
    check(f40.persos.count == 6 && f40.persos.allSatisfy { finite(stXYZ($0.world.columns.3)) }, "6 personnages v3 par image, matrices finies")
    // passagers posés exactement sur les ancres du radeau-Sam
    let samW = GilliganStory.raftWorld(f40.raftPos, L)
    let onAnchors = (0..<5).allSatisfy { i in
        let a = stXYZ((samW * GilliganStory.seat(i)).columns.3)
        return simd_length(f40.castaways[i] - a) < 0.25     // petits bonds de joie compris
    }
    check(onAnchors, "à 40 s les 5 naufragés sont posés sur les ancres du radeau-Sam")
    check(GilliganStory.frame(s: 30, layout: L).persos.first { $0.id == .sam }?.morph == 1 && GilliganStory.frame(s: 22, layout: L).persos.first { $0.id == .sam }?.morph == 0 && GilliganStory.frame(s: 51, layout: L).persos.first { $0.id == .sam }?.morph == 0,
          "Sam : toucan (22 s) → radeau (30 s) → toucan (51 s)")

    // 12b. particules (contrib/particules) : programme + GPU hors écran
    let sch = GilliganStoryFX.schedule(L)
    check(sch.map(\.t) == sch.map(\.t).sorted() && sch.allSatisfy { $0.t >= 0 && $0.t < StoryTimeline.total }, "particules : \(sch.count) événements triés, dans l'histoire")
    let fissT = sch.compactMap { if case .burst(.fissures, _, _) = $0.ev { return $0.t }; return nil }
    check(!fissT.isEmpty && fissT.allSatisfy { $0 >= StoryTimeline.quakeStart && $0 < StoryTimeline.quakeStart + 1 }, "fissures au début du séisme")
    let sandN = sch.filter { if case .burst(.sableImpact, _, _) = $0.ev { return true }; return false }.count
    check(sandN == 7, "7 impacts de sable (5 naufragés + Sam + caméra)")
    if let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue(), let sfx = GilliganStoryFX(device: dev, layout: L, island: island) {
        func tex(_ f: MTLPixelFormat) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: 640, height: 360, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            return dev.makeTexture(descriptor: d)!
        }
        let hdr = tex(.rgba16Float), dep = tex(.depth32Float)
        var s: Float = 20, okGPU = true
        while s < 50 {
            let fr = GilliganStory.frame(s: s, layout: L)
            sfx.update(story: fr)
            guard let cb = q.makeCommandBuffer() else { okGPU = false; break }
            let rp = MTLRenderPassDescriptor()
            rp.depthAttachment.texture = dep; rp.depthAttachment.loadAction = .clear; rp.depthAttachment.storeAction = .store; rp.depthAttachment.clearDepth = 1
            rp.colorAttachments[0].texture = hdr; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store
            cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
            let view = gLookAt(eye: fr.eye, center: fr.target, up: fr.up)
            let proj = gPerspective(fovY: fr.fovDeg * .pi / 180, aspect: 16 / 9, near: 0.3, far: 40000)
            sfx.encode(hdr: hdr, depth: dep, cb: cb, time: s, view: view, proj: proj)
            cb.commit(); cb.waitUntilCompleted()
            if cb.status == .error { okGPU = false; break }
            s += 1.0 / 30
        }
        check(okGPU, "particules : 30 s simulées sur le GPU sans erreur (\(GilliganStoryFX.status))")
        check(sfx.fx.spawnedTotal(of: .fumeeVolcan) > 100 && sfx.fx.spawnedTotal(of: .fissures) >= 5 && sfx.fx.spawnedTotal(of: .eclaboussures) > 100,
              "particules émises : fumée \(sfx.fx.spawnedTotal(of: .fumeeVolcan)), fissures \(sfx.fx.spawnedTotal(of: .fissures)), éclaboussures \(sfx.fx.spawnedTotal(of: .eclaboussures)), sable \(sfx.fx.spawnedTotal(of: .sableImpact))")
    } else {
        check(false, "particules : module indisponible (\(GilliganStoryFX.lastError ?? "pas de GPU"))")
    }

    // 13. directeur complet : globe → histoire → fin
    let d = GlobeDirector(config: GlobeConfig())
    var phases: [GlobePhase] = []
    var fin = 0
    d.onPhaseChange = { phases.append($0) }
    d.onFinished = { fin += 1 }
    var cues = 0
    d.onCue = { _ in cues += 1 }
    var t = 1000.0
    d.start(at: t)
    var whiteGap = false, wasDescent = false
    while t < 1000 + 21 + 57 + 2 {
        t += 1.0 / 60
        let f = d.update(time: t)
        if f.phase == .descent { wasDescent = true }
        if wasDescent && f.phase == .island && f.islandTime < 0.05 && !(f.fadeWhite && f.fade > 0.9) { whiteGap = true }
    }
    let want: [GlobePhase] = [.stars, .zoom, .orbit, .descent, .island, .hover, .beach, .quake, .raftOrbit, .disembark, .samOrbit, .buttBonk, .fadeOut, .finished]
    check(phases == want, "directeur : phases \(phases.map(\.description).joined(separator: " > "))")
    check(fin == 1, "onFinished appelé une fois")
    check(!whiteGap, "descente → arrivée : même blanc de nuage des deux côtés (pas de noir)")
    check(cues == StoryTimeline.cues.count, "toutes les cues émises (\(cues))")
}
MainActor.assumeIsolated { run() }
print("RÉSULTAT : \(ok) OK, \(ko) ÉCHEC")
exit(ko == 0 ? 0 : 1)
