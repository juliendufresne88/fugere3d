# Tetris Gilligan — personnages v3.2 (`contrib/personnages/v3`)

## Changelog

* **v3.2.0 (26/11/2026, demande de Master-Bait relayée de l'appel de Julien à 13 h 40)** — même format (TGM1, 3 LOD,
  atlas 4 × 4 en 1024², modules `PersonnagesV3` / `PersonnagesV3Metal`, schéma `resume.json` de la v3.1 + clé `details`) :
  * **Visages détaillés** (5 humains) : yeux, **sourcils en relief** (`sourcil_g` / `sourcil_d`), **paupières animables**
    (`paupiere_g` / `paupiere_d`, pivot au centre de l'œil), nez avec **narines**, **bouche en relief** (`bouche`, cavité
    sombre + lèvre supérieure) et **lèvre inférieure** articulée (`levre_inf`, enfant de `bouche`). Sourcils et bouche ne
    sont plus peints dans l'atlas. **Sam** : paupières et sourcils (plumes noires), narines sur le **gros bec** ; pas de bouche humaine.
    Ses **yeux sont sortis du crâne et dégagés de la racine du bec** (en v3/v3.1 ils étaient presque enfouis derrière le bec).
  * **Mains à doigts simplifiés** : paume + 4 doigts + pouce par main (5 morceaux séparés, détectés par le selftest),
    légèrement repliés.
  * **Vêtements** : plis (bas de pantalon, coudes, jupe plissée de Ginger, kimono, chandail), coutures (côtés, taille,
    braguette du jean, patte de boutonnage du professeur) et bords (côtes et poignets, revers du jean, ourlets, cordon et
    passepoil de la casquette, ruban et piqûres du bob de Sam). Notés dans `resume.json` → `details`.
  * **Silhouettes** (retouches modestes) : torse plus bombé (professeur, Daniel), touffes de cheveux gris plus hautes
    (professeur), volume des cheveux de Ginger, couettes de Mary Ann plus grosses (× 1,12), ligne des cheveux relevée.
  * **Animations** : idle **en boucle exacte de 12 s** pour chaque personnage (respiration, regard, sourcils, lèvre,
    **clignements**), plus 3 **réactions** par personnage : ligne complétée (`.tetris`, 1,6 s), Jell-O (`.jello`, 2,0 s),
    séisme (`.seisme`, 2,4 s). Nouveau fichier `PersoReactions.swift` (`PersoReaction`, `PersoClip`, `PersoPiste`, `PersoCle`).
  * **Décisions de Julien conservées** : capitaine à casquette, sans barbe ni canne ; professeur sans nœud, assiette ni
    gilet, Jell-O vert ; Ginger sans chapeau, ourlet à 0,59 ; Mary Ann haut rose vichy léger + jean + couettes + panier ;
    Daniel bandeau rouge, pantalon blanc long, ceinture noire, **sans ballon** ; Sam chandail rouge, gros bec, bob à plat, sans crête.
  * LOD haut toujours ≥ 8× la base (×8,89 à ×10,40). Selftest : **6468/6468** ; contrôles négatifs sur la v3.1 (216 échecs attendus).
* **v3.1 (26/11/2026, décisions de Julien à 12 h 06 et 12 h 07)** : léger quadrillage blanc (vichy) sur le haut rose de Mary Ann, comme
  la figurine (`VICHY_HAUT_MARY_ANN = True`, seul l'atlas de Mary Ann change) ; **ballon de Daniel San retiré** (pièce,
  tuile et animation), bras le long du corps ; panier de Mary Ann gardé. Nouveaux tests (quadrillage lu dans l'atlas PNG,
  absence du ballon) ; contrôle des couleurs adapté au quadrillage. Modules inchangés (`PersonnagesV3`) : la v3.1 remplace la v3.
* **v3** : maillages refaits d'après les 6 figurines 2D du jeu (détail ci-dessous).

**v3 = les maillages 3D de la v2, refaits pour ressembler aux 6 figurines 2D du jeu** (demande de Julien).
Les formes et les couleurs sont reprises de `GilliganMode.drawCharacter` (lu sur le Mac en lecture seule).
Le reste est inchangé : format TGM1, 3 LOD (LOD haut ≥ 8× la base), Sam toucan ⇄ radeau avec ses 5 ancres,
adaptateur Metal texturé, scène de plage facultative.

**Rien n'est intégré au jeu.** `Renderer.swift`, le `Package.swift` du jeu et le cœur C ne sont pas touchés.
La v1 (`contrib/personnages/`) et la v2 (`contrib/personnages/v2/`) restent telles quelles.
Style original : aucune ressemblance voulue avec des acteurs réels, aucun asset protégé, textures CC0 uniquement (voir CREDITS.md).

## Ce qui change par personnage

| Personnage | Retiré (v2) | Ajouté / modifié (v3) |
|---|---|---|
| **Capitaine Master-Bait LaVerge** | barbe et moustache, canne à pêche (`canne`), ancienne casquette orange | visage rasé ; **vraie casquette de capitaine** (pièce `casquette`, enfant de `tete`) : calotte blanche, bandeau noir, visière noire, insigne doré ; chandail tricot **bleu marine** ; pantalon **beige** ; les deux mains posées sur le ventre ; animation de canne supprimée |
| **Professeur Dufrane** | nœud papillon, assiette (`assiette`), gilet | chemise **blanche** à 4 boutons, pantalon foncé, cheveux gris, lunettes rondes ; il garde le **Jell-O translucide** (pièce `jello`, maintenant enfant de `torse`, tenu à deux mains) et sa cerise (`cerise`, enfant de `jello`). Le Jell-O passe au **vert** de la figurine (la v2 l'avait rouge) |
| **Ginger** | grand chapeau, ruban, fleur | **robe verte raccourcie** (ourlet à y ≈ 0,59 au lieu de 0,42, au-dessus du genou) ; tête nue ; **cheveux roux volumineux** ; boucles d'oreilles ; grain de beauté peint |
| **Mary Ann** | robe vichy, tablier, chignon | **haut rose** à léger quadrillage blanc (v3.1) (ourlet et encolure) ; **jean** bleu (taille, hanches, jambes, ceinture) ; **deux couettes** (`couette_g` / `couette_d`, avec élastiques). Panier gardé |
| **Daniel San** | casquette, camisole, short, ballon (v3.1) | **bandeau rouge** tout autour de la tête (pièce `bandeau`, nœud et 2 pans à droite) ; kimono blanc à revers croisés ; **pantalon blanc long** ; **ceinture noire bien visible** (pièce `ceinture`, enfant de `bassin` : anneau, nœud, 2 pans, en saillie de plus de 0,02 sur le kimono). **v3.1 : ballon retiré**, bras le long du corps |
| **Sam le toucan** | bouée (`bouee`), crête (`huppe`) | **chandail rouge** (pièce `chandail`, tricot côtelé) ; **bec plus gros** (orange, pointe rouge : hauteur 0,313 / largeur 0,249 contre 0,269 / 0,187 en v2) ; **bob blanc** (pièce `bob`) posé à plat sur le crâne, 4 mm au-dessus ; bavette blanche recentrée ; cercle blanc autour des yeux ; pattes orange |

Choix faits (à confirmer par Julien si besoin) :

* Haut de Mary Ann (v3.1) : léger quadrillage blanc comme sur la figurine. Bandes de 16 px de tuile (8 carreaux par
  tuile), 22 % de blanc aux croisements, 11 % sur une bande seule (`VICHY_PAS`, `VICHY_FORCE` dans `tg_chars.py`).
* Le panier de Mary Ann n'est pas sur la figurine ; Julien a décidé de le garder. Le ballon de Daniel est retiré en v3.1.
* La robe de Ginger est plus courte que sur la figurine (qui descend aux pieds), comme Julien l'a demandé.
* La crête de Sam est retirée pour que le bob tienne à plat sur la tête.

## Couleurs (sRGB, reprises de `GilliganMode.drawCharacter`)

| Personnage | Couleurs principales |
|---|---|
| Capitaine | chandail (0,15 ; 0,25 ; 0,60), pantalon (0,90 ; 0,85 ; 0,70), casquette blanche 0,97, visière (0,05 ; 0,05 ; 0,10), insigne (0,95 ; 0,75 ; 0,20) |
| Professeur | chemise 0,95, pantalon (0,30 ; 0,30 ; 0,35), cheveux (0,75 ; 0,75 ; 0,78), Jell-O (0,20 ; 0,85 ; 0,30) |
| Ginger | robe (0,10 ; 0,55 ; 0,32), cheveux (0,85 ; 0,30 ; 0,12) |
| Mary Ann | haut (0,95 ; 0,50 ; 0,60), jean (0,25 ; 0,40 ; 0,75), cheveux (0,40 ; 0,25 ; 0,12) |
| Daniel San | kimono 0,97, ceinture 0,05, bandeau (0,85 ; 0,10 ; 0,12) |
| Sam | corps (0,12 ; 0,12 ; 0,14), chandail (0,85 ; 0,15 ; 0,12), bavette (0,98 ; 0,98 ; 0,95), bec (1 ; 0,6 ; 0,1) à pointe (0,9 ; 0,2 ; 0,1), bob (0,97 ; 0,97 ; 0,93) |

Les teintes de peau sont celles des figurines. `Tools/verif/verifier_couleurs.py` compare la couleur moyenne de chaque
tuile d'atlas à ces valeurs : **28/28 conformes** (tolérance 0,10). Pour le haut à quadrillage de Mary Ann, le contrôle
mesure séparément les carreaux roses purs (comparés au rose de la figurine), l'écart des croisements (entre 0,04 et 0,20 :
léger mais visible ; mesuré 0,070) et la moyenne attendue après mélange avec le blanc. Les aperçus Cycles éclaircissent les couleurs (lumière
de plage) : le chandail du capitaine y paraît plus clair qu'en jeu.

## Contenu

```
v3/                                (dossier v3.2 sur la box ; s'installe dans contrib/personnages/v3)
  Package.swift                    paquet SwiftPM autonome (PersonnagesV3, PersonnagesV3Metal, selftest-v3)
  README.md  CREDITS.md  MANIFEST.sha256
  Sources/PersonnagesV3/           cœur Swift pur (Linux et macOS) : TGModele, PersoAnimation, PersoReactions (v3.2), SamRadeau, PersoV3,
                                   PlageScene, PersoComptes (généré), PersoShaderSource, PersoMath
  Sources/PersonnagesV3Metal/PersoMetalV3.swift   adaptateur Metal texturé (#if canImport(Metal))
  Shaders/PersonnagesV3.metal      shader (fonctions persoV3VS / persoV3PS / persoV3ShadowVS)
  Resources/personnages/           <id>_lod0/1/2.tgm, <id>_atlas.png (1024²), <id>.obj + .mtl, samLeToucan_radeau.obj,
                                   resume.json (tuiles, pièces, éléments, tête, comptes)
  Resources/plage/                 scène de plage (inchangée depuis la v2)
  Tests/selftest/main.swift        tests (Linux/macOS, sans GPU) : sections v3, v3.1 et v3.2 (doigts, visage, vêtements, animations, contrôles négatifs)
  Tests/selftest/PNGLecture.swift  décodeur PNG minimal (tests du contenu des atlas, v3.1)
  Tools/generateur/                générateur Python (NumPy + Pillow) ; generer_comptes.py régénère PersoComptes.swift
  Tools/verif/verifier_couleurs.py contrôle des couleurs d'atlas contre les figurines
  Tools/rendu/                     rendu_blender.py (aperçus Cycles), figurines_2d.py, planches.py
  apercus/                         aperçus marqués APERÇU
  meta/ETAT.json                   état d'avancement de la livraison v3.2 (reprise après interruption)
```

Identifiants (`PersoID`) inchangés : `capitaineMasterBaitLaVerge`, `professeurDufrane`, `ginger`, `maryAnn`, `danielSan`, `samLeToucan`.

### Pièces et tuiles par personnage (LOD haut)

* Capitaine : pièces humaines + `casquette` ; tuiles peau, visage, chandail_bleu, pantalon_beige, bottes, semelle,
  casquette_blanche, visiere_noire, bande_noire, insigne_or, oeil, ceinture.
* Professeur : pièces humaines + `jello`, `cerise` ; tuiles chemise_blanche, pantalon_fonce, souliers, cheveux_gris,
  monture, jello, cerise, creme…
* Ginger : pièces humaines seules ; tuiles robe_verte, cheveux_roux, or, sandale…
* Mary Ann : pièces humaines + `couette_g`, `couette_d`, `panier` ; tuiles haut_rose, jean, cheveux_bruns, elastiques, osier…
* Daniel San : pièces humaines + `bandeau`, `ceinture` (plus de `ballon` depuis la v3.1).
* Sam : `corps`, `tete`, `bob`, `chandail`, ailes, queue, pattes.

**v3.2 : nouvelles pièces** (5 humains) `sourcil_g`, `sourcil_d`, `paupiere_g`, `paupiere_d`, `bouche` (enfants de `tete`),
`levre_inf` (enfant de `bouche`) ; Sam : `sourcil_g`, `sourcil_d`, `paupiere_g`, `paupiere_d`. Nouvelles tuiles :
`levres`, `bouche_int` (humains) et `sourcils` (capitaine, Ginger) ; les doigts font partie des pièces `main_g` / `main_d`.

La liste exacte est dans `Resources/personnages/resume.json` (v3.2 : `version` = "3.2.0" et, par personnage, `details`
= plis / coutures / bords / doigts / traits_visage).

### Triangles : base → LOD haut / moyen / bas (avant v3.1 → après v3.2)

« Base » = le plan lui-même à q = 1 (densité 1). Même méthode qu'en v2 pour le LOD haut (q = 2,7, densité 2,7).
Les doigts et les traits du visage sont gardés dans les 3 LOD ; les plis, coutures et bords fins seulement à q ≥ 0,99
(base et LOD haut).

| Personnage | Base v3.1 → v3.2 | **LOD haut** v3.1 → v3.2 | Facteur v3.2 | LOD moyen v3.1 → v3.2 | LOD bas v3.1 → v3.2 |
|---|---:|---:|---:|---:|---:|
| Capitaine | 15 016 → 21 444 | 131 472 → **191 634** | ×8,94 | 8 948 → 11 168 | 5 380 → 7 156 |
| Professeur | 15 468 → 21 740 | 134 924 → **197 944** | ×9,11 | 9 436 → 11 896 | 6 112 → 8 008 |
| Ginger | 17 800 → 23 280 | 189 062 → **242 172** | ×10,40 | 9 912 → 12 132 | 5 686 → 7 462 |
| Mary Ann | 18 376 → 23 784 | 167 122 → **219 912** | ×9,25 | 10 708 → 12 928 | 6 512 → 8 288 |
| Daniel San | 16 844 → 22 372 | 155 706 → **209 232** | ×9,35 | 9 756 → 11 976 | 6 116 → 7 892 |
| Sam | 17 448 → 21 160 | 150 556 → **188 216** | ×8,89 | 10 302 → 11 366 | 8 026 → 8 698 |
| Plage (inchangée) | 87 216 | 791 160 | ×9,07 | | |

## Format TGM1 (simple, pour Swift)

Petit-boutiste. En-tête 96 octets : `"TGM1"`, 7 × u32 (version = 1, nbSommets, nbIndices, nbPièces, nbAncres,
aMorph, lod), `char[64]` nom(s) de texture (séparés par « , »). Puis : sommets `nbSommets × (pos 3f, normale 3f, uv 2f)`
= **32 octets, chargeables tels quels dans un MTLBuffer** ; indices u32 ; pièces de 68 octets
`{char[32] nom, i32 parent, 3f pivot, u32 iDébut, iNombre, vDébut, vNombre, drapeaux}` (bit 0 = translucide, bits 8–15 =
index de texture) ; si aMorph, cible `nbSommets × (pos 3f, normale 3f)` ; ancres `{char[32] nom, u32 triangle, 3f barycentriques}`.
Les mêmes maillages existent en **OBJ + MTL** (LOD haut) pour tout autre outil.

## API (module `PersonnagesV3`)

```swift
import PersonnagesV3

let cat = PersoCatalogue(dossier: URL(fileURLWithPath: ".../contrib/personnages/v3/Resources"))
let ginger = try cat.modele(.ginger, lod: .haut)            // TGModele : sommets [Float] (8/sommet), indices [UInt32], pièces
let mats   = PersoAnimation.matrices(ginger, .ginger, temps: t)   // [PMat4], une par pièce, repère modèle
// rendu CPU / export : PersoPose.appliquer(ginger, mats) ; pose libre : PersoPose.matrices(modele, ["tete": PersoArticulation(rotation: …)])
```

### Animations v3.2 : idle en boucle et réactions

```swift
// idle seul (boucle exacte de PersoAnimation.periodeRepos = 12 s, clignements compris)
let mats = PersoAnimation.matrices(m, .ginger, temps: t)
// réaction déclenchée à l'instant t0 (ligne complétée, Jell-O, séisme) : additive par-dessus l'idle
let mats2 = PersoAnimation.matrices(m, .ginger, temps: t, reaction: .tetris, depuis: t - t0)
// à depuis ≤ 0 ou ≥ reaction.duree, le résultat est exactement l'idle (retour au repos garanti) : on peut laisser
// `reaction` tant que l'on veut, ou repasser `nil`.
let a = PersoAnimation.articulations(.ginger, temps: t, reaction: .jello, depuis: dt)   // [String: PersoArticulation]
// clés exportables (moteur tiers, Blender…) : PersoClip { nom, duree, boucle, pistes [PersoPiste { piece, cles [PersoCle] }] }
let idle = PersoAnimation.clipRepos(.ginger, pas: 0.25)   // boucle (clé finale = clé 0)
let clip = PersoAnimation.clip(.ginger, .seisme)          // clés à 0 et à la durée = repos ; interpolation smoothstep
precondition(clip.erreurs().isEmpty)
```

| Réaction | Durée | Contenu commun | Particularités |
|---|---|---|---|
| `.tetris` (ligne complétée) | 1,6 s | accroupi → saut → réception (genoux fléchis, pieds au sol), torse et tête en arrière, sourcils levés, grands yeux, bouche ouverte | capitaine, Daniel : les deux bras en l'air (Daniel plie les avant-bras) ; professeur : petit saut, garde le Jell-O, qui gigote (écrasement) avec la cerise ; Ginger : bras gauche en l'air, bras droit (déjà levé au repos) qui s'agite ; Mary Ann : bras gauche en l'air, panier qui balance, couettes qui volent ; Sam : saut, ailes qui battent, queue et tête relevées |
| `.jello` | 2,0 s | corps qui ondule comme du Jell-O et s'amortit (torse, bassin, tête), genoux un peu fléchis, bras écartés pour l'équilibre, sourcils levés | professeur : le Jell-O tremble fort (écrasement/cisaillement `extra`) et la cerise ballotte, les bras le tiennent ; Ginger : bras gauche écarté, bras droit qui s'agite ; Mary Ann : panier et couettes qui ballottent ; Sam : corps, tête, ailes et queue qui ondulent |
| `.seisme` | 2,4 s | genoux fléchis, tremblement rapide et amorti du bassin, torse penché, regard inquiet à gauche puis à droite, sourcils froncés | Daniel : **posture de la grue** (genou gauche levé, bras en croix) ; capitaine : bras écartés ; professeur : le Jell-O tremble ; Ginger et Mary Ann : bras écartés, panier et couettes qui ballottent (Mary Ann) ; Sam : pattes fléchies, ailes écartées, regard à gauche/droite |

Amplitude max d'un sommet (LOD bas, unités du modèle ≈ m) et nombre de pistes / clés : voir la sortie du selftest
(« Animations v3.2 »). Sam sur le radeau : les matrices de Sam viennent de `SamRadeau.etat(...)` (idle et clignements
pondérés par `1 − p`, nuls à p = 1) ; pour une réaction de Sam pendant l'étirement, multiplier `poids` par `1 − p`.
Le Jell-O : l'idle (et `clipRepos`) ne contient pas le cisaillement continu du Jell-O, qui reste calculé par `matrices(…)`.

### Sam : toucan ⇄ radeau (progression 0 → 1 → 0)

```swift
let sam = try SamRadeau(modele: try cat.modele(.sam, lod: .haut))
let p = sam.progression(cycle: c)                // c ∈ [0, 1) en boucle : montée 0–0,3, palier, descente 0,7–1
var v = sam.modele.sommets
sam.deformer(progression: p, dans: &v)           // sans allocation ; ou sam.sommets(progression:)
let ancres = sam.ancres(sommets: v)              // 5 × SamAncre {nom, passager, position, normale, repere}
let passagers = sam.passagers(cycle: c, sommets: v)   // SamPassager {id, matrice (repère de Sam), presence 0…1}
let etat = sam.etat(cycle: c, temps: t)          // tout d'un coup : p, sommets, matrices de Sam, passagers
```

* **Déformation continue, même topologie** : `pos(p) = repos + (cible − repos) ⊙ (e_h, e_v, e_h)` avec
  `e_h = smootherstep(p) + 0,12·sin(πp)·sin(3πp)` (étirement élastique, léger dépassement) et `e_v = smoothstep(p)`
  (aplatissement) ; normales interpolées puis normalisées. p = 0 donne exactement le toucan, p = 1 exactement le radeau.
* **Le radeau** : la peau du corps devient un plateau superelliptique ≈ 3,9 × 3,0 unités, dessus à y = 0,40 ; le **chandail rouge**
  devient le boudin rouge du bord (v3 : il n'y a plus de bouée), la tête et le bob se posent ensemble à l'avant (bec en proue), les ailes à plat sur les côtés, la queue en
  gouvernail, les pattes repliées dessous.
* **Ancres** (triangle + barycentriques sur le dessus du plateau, elles suivent la surface à tout p) : `capitaine`,
  `professeur`, `ginger` à l'arrière, `maryAnn`, `danielSan` à l'avant ; espacées de plus de 0,9.
* **Passagers** : matrice = repère de l'ancre · chute · échelle (`echellePassagers`, 0,8 par défaut). Ils arrivent en fin
  de montée, restent pendant le palier et repartent au début de la descente (`presence` = 0 → ne pas les dessiner).
  Matrice finale d'une pièce d'un passager : `monde_Sam · passager.matrice · PersoAnimation.matrices(…)[pièce]`.
* L'idle de Sam est atténué par (1 − p) pour que le radeau reste plat.

## Adaptateur Metal texturé (module `PersonnagesV3Metal`)

`PersoMetalV3` crée **ses propres pipelines** à partir de `Shaders/PersonnagesV3.metal` (compilé à l'exécution via
`makeLibrary(source:)`) : sommets stride 32 (position `float3` @0, normale `float3` @12, UV `float2` @24),
`buffer(1)` = `PersoV3Frame` (vue-projection, lumière, caméra, brouillard), `buffer(2)` = `PersoV3Piece`
(matrice modèle, matrice des normales, teinte, paramètres), `texture(0)` + `sampler(0)`.
Pipelines : opaque, **translucide** (mélange alpha, profondeur sans écriture, tri arrière → avant), **ombre**
(profondeur seule, pièces opaques). Textures chargées par `MTKTextureLoader` (mipmaps, origine en haut à gauche).
Sommets **dynamiques** (Sam, eau) : 3 tampons en anneau, `mettreAJourSommets`.

### Le brancher (Renderer.swift n'est pas modifié par ce module)

1. Copier `v3/` dans `~/TetrisGilligan/contrib/personnages/v3/` (voir plus bas).
2. Compiler les sources dans le target du jeu, **ou** ajouter le paquet local : `.package(path: "contrib/personnages/v3")`
   puis les produits `PersonnagesV3` et `PersonnagesV3Metal` — c'est une décision de l'intégrateur, rien n'est modifié ici.
3. À l'initialisation (formats de la passe principale du jeu) :

```swift
let cat = PersoCatalogue(dossier: dossierResources)
let v3  = try PersoMetalV3(device: device, config: .init(couleur: view.colorPixelFormat,
                                                        profondeur: view.depthStencilPixelFormat, echantillons: view.sampleCount))
for id in PersoID.allCases {
    try v3.charger(try cat.modele(id, lod: .haut), cle: "\(id.fichier)#0",
                   textures: dossierResources.appendingPathComponent("personnages"), dynamique: id == .sam)
}
```

4. À chaque image, **après** les dessins du jeu, dans le même encodeur :

```swift
let e = sam.etat(cycle: c, temps: t)
v3.mettreAJourSommets(v3.modeles["samLeToucan#0"]!, e.sommets)
var dessins = [PersoDessin(cle: "samLeToucan#0", monde: mondeSam, pieces: e.matricesSam, centre: posSam)]
for p in e.passagers where p.presence > 0 {
    let m = try cat.modele(p.id)
    dessins.append(PersoDessin(cle: "\(p.id.fichier)#0", monde: mondeSam * p.matrice,
                               pieces: PersoAnimation.matrices(m, p.id, temps: t), centre: posSam))
}
v3.dessiner(dessins, frame: PersoV3Frame(viewProj: viewProj, camera: cameraPos), encoder: enc)
enc.setRenderPipelineState(pipelineDuJeu); enc.setDepthStencilState(profondeurDuJeu)   // restaurer l'état du jeu
```

Points à vérifier sur le Mac : si la passe du jeu a plusieurs attachements couleur (MRT), renseigner
`config.autresCouleurs` ; si les personnages apparaissent « retournés » (faces arrière), passer
`config.faceAvant = .clockwise` ou `config.cull = .none` ; `config.texturesSRGB = true` si la cible est en `_srgb`.
Ombres : `v3.dessinerOmbres(dessinsLODbas, frame:, encoder: encodeurOmbre)` avec `config.ombre` = format de la carte d'ombre.

## Scène de plage optionnelle (haute densité)

Sable en relief (dunes, rides, pente vers la mer), eau en grille animable (translucide), **6 palmiers** (stipe
courbe à bourrelets, 9 palmes à folioles, noix de coco), 4 rochers. Textures CC0 répétées (sable Poly Haven, eau du
pack, écorce de palmier Poly Haven, feuille ambientCG du pack). Le « décor de base » est la même scène à q = 1.

| Élément | Décor de base | **Haute densité** | Facteur |
|---|---:|---:|---:|
| Sable (relief) | 2 496 | 22 464 | ×9.00 |
| Rochers (4) | 784 | 7 728 | ×9.86 |
| Eau (grille animable) | 1 760 | 15 840 | ×9.00 |
| Troncs de palmier (6) | 11 760 | 109 872 | ×9.34 |
| Couronnes : palmes + noix de coco (6) | 70 416 | 635 256 | ×9.02 |
| **Total** | **87 216** | **791 160** | **×9.07** |

### Activer la scène de plage (intégrateur)

La scène est **désactivée par défaut** : le jeu ne la charge jamais tout seul, et aucun fichier du jeu n'est modifié.
Pour l'activer :

```swift
if cat.plageDisponible {                                   // fichiers présents dans Resources/plage
    let plage = try PlageScene(modele: try cat.plage(haute: true))   // haute: false → décor de base (×1)
    let gpu = try v3.charger(plage.modele, cle: "plage", textures: dossierResources.appendingPathComponent("plage"),
                             dynamique: true)                   // dynamique seulement si vagues animées
    // chaque image (facultatif) :
    var v = plage.modele.sommets; plage.vagues(temps: t, dans: &v); v3.mettreAJourSommets(gpu, v)
    dessins.insert(PersoDessin(cle: "plage", monde: mondePlage, pieces: plage.matrices(temps: t), centre: .zero), at: 0)
}
```

Repère de la scène : aire de jeu près de l'origine (quasi plate), mer vers −Z, niveau de l'eau y = −0,25, ≈ 48 × 26
unités de sable ; placer `mondePlage` (translation / échelle) pour la mettre sous le plateau de jeu. Le brouillard de
`PersoV3Frame` (`fog: (début, fin, force)`) masque le bord de l'eau au loin. Coût : ≈ 790 000 triangles, 503 000
sommets (16 Mo) — garder `haute: false` sur les machines modestes. L'eau est translucide : elle est dessinée dans la
passe translucide, après les opaques. Régénérer : `python3 Tools/generateur/tg_plage.py Resources/plage`.


### Le boudin du radeau vient du chandail (v3)

La bouée n'existe plus. À p = 1, le **chandail rouge** de Sam devient le tube fermé du bord : chaque sommet du chandail
est placé sur le bord superelliptique du plateau à partir de ses UV (φ = 2π·u autour du corps, ψ = (2v − 1)π autour du
tube), avec un paramètre polaire pour couvrir tout le tour sans trou. La tête et le bob suivent la même transformation
rigide (le bob reste posé). La bavette est réduite pour ne pas se confondre avec le bob vu de dessus. La déformation reste
la même formule, continue, même topologie ; les 5 ancres restent sur la surface à tout p (vérifié par le selftest).

## Notes d'intégration (rien n'est intégré)

* **La v3 remplace la v2** : les noms publics (`TGModele`, `PersoCatalogue`, `SamRadeau`, `PersoID`, `PersoDessin`…)
  sont les mêmes. **Ne pas mettre les sources v2 et v3 dans le même target** (doublons de types). Seuls changent les
  modules (`PersonnagesV3`, `PersonnagesV3Metal`), `PersoMetalV3`, `PersoV3Frame`, `PersoV3Piece` et les fonctions du shader `persoV3*`.
* Le Mac a déjà une copie des sources v2 dans `macos/Sources/BlocFugeur3D/PersonnagesV2`. Pour passer en v3, il faut la
  remplacer (pas l'ajouter), puis renommer les usages `PersoMetalV2` / `PersoV2Frame` / `PersoV2Piece`.
* **Pièces renommées ou retirées** : `canne`, `assiette`, `bouee` n'existent plus ; `casquette`, `couette_g`,
  `couette_d`, `bandeau`, `ceinture`, `chandail`, `bob` sont nouvelles ; `jello` est maintenant enfant de `torse`.
  Tout code d'intégration qui cherche une pièce par son nom (par exemple `GilliganPersoGPU`) doit être mis à jour.
* **v3.2 : nouvelles pièces** `sourcil_*`, `paupiere_*`, `bouche`, `levre_inf` (et doigts dans `main_*`). Un intégrateur
  qui dessine pièce par pièce n'a rien à changer (mêmes drapeaux, même atlas) ; un code qui liste les pièces par nom les verra.
  `PersoAnimation.matrices(m, id, temps:)` garde sa signature ; la surcharge `reaction:depuis:` est nouvelle.
* **Ne pas appliquer `tools-gilligan/retint.py` à la v3.** Ce script recolore les atlas v2 par numéro de tuile ; les
  tuiles ont changé, et les couleurs v3 sont déjà celles des figurines.

## Tests (Linux, sans GPU)

`swift run -c release selftest-v3` (ou `... selftest-v3 <Resources> --export <dossier>`). Tous les tests de la v2 sont
gardés (maillages fermés, UV, normales, hiérarchie, atlas 1024², LOD haut ≥ 8× la base, Sam continu, ancres sur la
surface, shader identique au `.metal`, plage, crédits). La nouvelle section **« v3 : corrections d'après les figurines du jeu »**
vérifie, dans les 3 LOD :

* **Absents** : barbe, moustache, canne, ancienne casquette (capitaine) ; nœud papillon, assiette, gilet (professeur) ; chapeau, ruban, fleur
  (Ginger) ; robe vichy, tablier, chignon (Mary Ann) ; casquette, camisole, short (Daniel) ; bouée, crête (Sam). Pièces, tuiles et
  éléments, plus des tests géométriques (zone de barbe vide, zone du nœud vide, tête de Ginger de rayon < 0,40…).
* **Présents** : casquette avec visière en avant et au-dessus du crâne ; Jell-O vert entre les mains ; robe de Ginger
  avec ourlet > 0,55 ; jean et couettes sur les côtés de Mary Ann ; bandeau sur tout le tour de la tête, pantalon long,
  ceinture en saillie ;  chandail rouge, bob hors de la tête et en contact
  (0,995 ≤ q ≤ 1,03), centré, bec ≥ 0,30 × 0,23 ; boudin issu du chandail sur les 36 secteurs du bord à p = 1.

Tests ajoutés en v3.1 :

* **Quadrillage de Mary Ann** : `Tests/selftest/PNGLecture.swift` (petit décodeur PNG sans dépendance) lit
  `maryAnn_atlas.png` ; sur la tuile `haut_rose`, les carreaux roses purs doivent avoir le rose de la figurine, les
  croisements doivent être plus clairs de 0,04 à 0,20, et toutes les rangées « bande » plus claires que les rangées « rose ».
* **Ballon de Daniel absent** : ni pièce `ballon` dans les 3 LOD, ni tuile `ballon` dans l'atlas, ni clé `ballon` dans
  l'animation de repos ; mains le long du corps, sans recouvrir la ceinture.

Résultat sur la box (extraction propre de l'archive) : **2972/2972 vérifications réussies**. Contrôles négatifs : le même
selftest lancé sur les ressources v3 donne 14 échecs (quadrillage absent, ballon présent…), sur les ressources v2 169 échecs.
`python3 Tools/verif/verifier_couleurs.py` : **28/28**.

Tests ajoutés en v3.2 :

* **Doigts** : dans les 3 LOD, chaque main a 5 doigts séparés (morceaux fermés hors paume), `resume.json` → `doigts` = 5/5,
  longueur de main plausible.
* **Visage** : pièces `sourcil_*`, `paupiere_*`, `bouche`, `levre_inf` présentes dans les 3 LOD, rattachées à la tête
  (lèvre à la bouche), sourcils au-dessus des yeux, bouche dessous et centrée, symétrie gauche/droite, sur la face avant,
  paupières collées à l'œil ; tuiles `levres` / `bouche_int` ; Sam : paupières et sourcils, pas de bouche humaine, et ces
  pièces suivent la tête sur le radeau.
* **Vêtements** : `details` non vide (plis, coutures, bords) ; plis du bas de pantalon mesurés (variation du rayon > 0,10).
* **Animations** : idle qui boucle sur 12 s (écart < 1e-4), clés idle = idle procédural, clignements présents mais brefs ;
  pour chaque réaction : clés présentes pour les pièces attendues (bassin, torse, tête, bras, jambe, sourcils,
  paupières, lèvre ; Jell-O, panier, couettes, ailes selon le personnage), aucune pièce absente ou retirée (ballon,
  canne, chapeau), clé 0 et clé finale au repos, **retour exact à l'idle** à `depuis = durée`, mouvement réel (> 0,05),
  pas d'à-coup (< 0,12 par 1/60 s), pieds jamais sous le sol ; le Jell-O du professeur tremble.
* **Contrôles négatifs** : clips cassés fabriqués (clé finale manquante, non-retour au repos, clés non triées, boucle
  ouverte, clip immobile) détectés ; sur les ressources v3.1 (dossier frère `../v3.1` ou `--v31`) : pas de doigts, pas de
  traits articulés, pas de `details`, plis du pantalon plus faibles, comptes différents.

Résultat sur la box (extraction propre de l'archive v3.2) : **6468/6468 vérifications réussies**. Le même selftest lancé sur
les ressources v3.1 donne **216 échecs** (doigts, visage, détails, version, comptes…), sur les ressources v3 **228 échecs**.
`python3 Tools/verif/verifier_couleurs.py` : **28/28**.

## Ce qui est vérifié / ce qui ne l'est pas

* **Vérifié** (box Linux, Swift 6.0.3) : compilation de `PersonnagesV3`, `PersonnagesV3Metal` (vide sous Linux) et
  `selftest-v3` ; tous les tests ci-dessus ; couleurs d'atlas ; aperçus rendus avec Blender Cycles **à partir des OBJ
  exportés par le code Swift** (poses et radeau compris).
* **Non vérifié** : `PersoMetalV3.swift` et `PersonnagesV3.metal` ne sont ni compilés ni exécutés (pas de Metal sous
  Linux) ; intégration dans le jeu ; performances sur le Mac ; rendu final dans le jeu (les aperçus sont des rendus
  Cycles, pas le shader du jeu). La planche « figurines / v3 » montre des figurines **reconstruites d'après le code** de
  `drawCharacter`, pas une capture du jeu.
* **v3.2, non vérifié** : les animations n'ont été vues que par les tests et par des poses fixes rendues dans Cycles
  (pas de vidéo, pas de lecture dans le jeu) ; la sensation de rythme est à juger par Julien. Les retouches de
  silhouette sont modestes. Les paupières/sourcils sont des pièces rigides (pas de déformation de peau).

## Régénérer

```sh
cd Tools/generateur && python3 generer_personnages.py ../../Resources/personnages && python3 generer_comptes.py ../..
cd ../.. && swift run -c release selftest-v3 && python3 Tools/verif/verifier_couleurs.py
```

Sources CC0 attendues dans `TG_TEX_SRC` (voir CREDITS.md). Aperçus : `selftest-v3 --export <dossier>`, puis
`Tools/rendu/rendu_blender.py` (Blender) et `python3 Tools/rendu/planches.py <rendus v3.2> <rendus v3.1> apercus <Resources v3.1> Resources`.

## Aperçus (`apercus/`, tous marqués APERÇU)

`apercu-personnage-<id>.png` (×6, v3.2), `apercu-portrait-avant-apres-<id>.png` (×6 : corps et visage v3.1 → v3.2,
même caméra), `apercu-comparaison-v3.1-v3.2.png` (planche comparative), `apercu-planche-v3.2.png`,
`apercu-reactions-v3.2.png` (une pose clé par réaction et par personnage), `apercu-comparaison-figurines-v3.2.png`,
`apercu-radeau-1-etirement.png`, `apercu-radeau-2-radeau-charge.png`, `apercu-radeau-3-desetirement.png`.

## Installation sur le Mac (faite par Julien, pas par l'agent)

Copier l'archive `tetris-gilligan-personnages-v3.2.tar.gz` **directement** dans `~/TetrisGilligan/contrib/personnages/v3/`
(pas de /tmp). La v3.2 remplace la v3.1 : elle contient tous les fichiers de la v3.1 (même arborescence) plus
`Sources/PersonnagesV3/PersoReactions.swift` et `apercus/` renouvelé, donc l'extraction par-dessus une v3.1 suffit
(les anciens aperçus `apercu-planche-v3.png`, `apercu-comparaison-v2-v3.png`, `apercu-comparaison-figurines-v3.png`
resteront s'ils étaient déjà là ; ils ne sont pas dans le MANIFEST v3.2). Puis :

```sh
cd ~/TetrisGilligan/contrib/personnages/v3 && tar xzf tetris-gilligan-personnages-v3.2.tar.gz && rm tetris-gilligan-personnages-v3.2.tar.gz
shasum -a 256 -c MANIFEST.sha256
swift run -c release selftest-v3
```
