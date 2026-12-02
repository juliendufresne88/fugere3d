import Foundation
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let gdir = URL(fileURLWithPath: CommandLine.arguments[2])
let textes = try! TgInterfaceTextes.load(extra: [gdir.appendingPathComponent("textes-interface.json")])
var scores = TgHighScores()
scores.add(score: 7082, nom: "???", lignes: 18, niveau: 1, date: "2026-12-01T07:00:00Z", mode: "gilligan")
let snap = TgHudSnapshot(score: 7082, best: 7082, level: 1, lines: 18, jelloLocked: 8, jelloFilled: 2, nextPiece: 3)
var board: [(Int,Int,Int)] = []
for y in 0..<6 { for x in 0..<10 where (x+y)%4 != 0 { board.append((x,y,1+(x+y)%8)) } }
let argsState = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : ""
for s in TgUiScreen.allCases {
    var st = TgUiState(screen: s)
    if s == .over { st.saisieNomActive = true; st.saisieNom = "JU" }
    if argsState == "scroll" { st.defilementCredits = CGFloat(Double(CommandLine.arguments[4]) ?? 0); st.indexSucces = Int(CommandLine.arguments[4]) ?? 0 }
    TgInterfaceDraw.renderPNG(url: out.appendingPathComponent("\(s.rawValue).png"), screen: s, state: st, snap: snap, scores: scores, textes: textes, board: board, credits: textes.credits, succes: textes.succes, guide: textes.guide)
}
print("ok")
