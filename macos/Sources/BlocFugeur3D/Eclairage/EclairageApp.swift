// EclairageApp.swift — pont entre l'app et le module (à copier AVEC Sources/ dans l'app).
// Ne compile qu'avec les sources de l'app : il lit GlobeFrame, StoryFrame et EngloutissementFX
// (contrib/particules : fx.flashIntensity et fx.lavaGlow, en LECTURE seulement).
import simd

extension EclEntrees {
    /// Entrées d'une image de l'île. `cratere` = `StLayout.crater` (repère île).
    @MainActor
    init(frame f: GlobeFrame, cratere: SIMD3<Float>, fx: EngloutissementFX?) {
        self.init()
        soleilDir = f.sunDir
        oeil = f.eye
        vise = f.target
        self.cratere = cratere
        if let st = f.story {
            temps = st.time
            seisme = st.quake
            eruption = st.eruption
            ile = st.islandModel
            if let fx {
                eclair = fx.flashIntensity
                lueurLave = fx.lavaGlow
            } else {
                lueurLave = st.eruption              // secours si le module de particules manque
            }
        }
    }
}
