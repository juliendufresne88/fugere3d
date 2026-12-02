#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Instrumentation OPTIONNELLE pour la mesure par image (TG_PERF_IMAGES=1). Ne s'applique QUE sur une COPIE de l'arbre
déjà patchée v3 (v3/_tmp/mesurecheck-*/b). 08_mesure_patch_check.command en tire mesure-en-jeu/integration-mesure.patch.
Usage : edit_mesure.py <copie>/macos/Sources/BlocFugeur3D/Globe/GlobeScene.swift"""
import re
import sys

p = sys.argv[1]
if "/_tmp/" not in p:
    sys.exit("refus : ce script ne modifie qu'une copie située dans v3/_tmp/")
s = open(p, encoding="utf-8").read()


def rep(a, b):
    global s
    if s.count(a) != 1:
        sys.exit("motif introuvable ou multiple (%d) : %r" % (s.count(a), a[:80]))
    s = s.replace(a, b)


rep("    private let gpu = Gpu()\n",
    "    private let gpu = Gpu()\n"
    "    // Mesure en jeu (contrib/camera-gags-3d/v3/mesure-en-jeu, optionnel) : TG_PERF_IMAGES=1 → une ligne « perfimg » par image,\n"
    "    // écrite d'un bloc au changement de phase (aucune écriture disque par image). Sans la variable : comportement inchangé.\n"
    "    final class GpuImages: @unchecked Sendable {\n"
    "        let lock = NSLock(); var d: [Int: Double] = [:]\n"
    "        func put(_ k: Int, _ v: Double) { lock.lock(); d[k] = v; lock.unlock() }\n"
    "        func take(_ ks: [Int]) -> [Int: Double] {\n"
    "            lock.lock(); defer { lock.unlock() }\n"
    "            var r: [Int: Double] = [:]; for k in ks { r[k] = d.removeValue(forKey: k) }; return r\n"
    "        }\n"
    "    }\n"
    "    private let perImage = ProcessInfo.processInfo.environment[\"TG_PERF_IMAGES\"] == \"1\"\n"
    "    private let gpuImages = GpuImages()\n"
    "    private var imageIndex = 0\n"
    "    private var imageRows: [(k: Int, now: Double, dt: Double, lens: Float?, story: Float?)] = []\n")
rep("    func frame(phase p: String, now: Double, tris: Int, cb: MTLCommandBuffer, w: Int, h: Int) {\n",
    "    func frame(phase p: String, now: Double, tris: Int, cb: MTLCommandBuffer, w: Int, h: Int, lens: Float? = nil, story: Float? = nil) {\n")
rep("        cb.addCompletedHandler { c in let d = c.gpuEndTime - c.gpuStartTime; if d > 0 { g.add(d) } }\n",
    "        cb.addCompletedHandler { c in let d = c.gpuEndTime - c.gpuStartTime; if d > 0 { g.add(d) } }\n"
    "        let k = imageIndex; imageIndex += 1\n"
    "        if perImage { let gi = gpuImages; cb.addCompletedHandler { c in let d = c.gpuEndTime - c.gpuStartTime; if d > 0 { gi.put(k, d) } } }\n")
rep("        if dt > 1.0 / 50 { slow += 1 }\n",
    "        if dt > 1.0 / 50 { slow += 1 }\n"
    "        if perImage { imageRows.append((k, now, dt, lens, story)) }\n")
rep("                     phase, size, Double(frames) / sumDt, maxDt * 1000, slow, frames, gn > 0 ? gs / Double(gn) * 1000 : 0, gm * 1000, maxTris))\n",
    "                     phase, size, Double(frames) / sumDt, maxDt * 1000, slow, frames, gn > 0 ? gs / Double(gn) * 1000 : 0, gm * 1000, maxTris))\n"
    "        if perImage, !imageRows.isEmpty {\n"
    "            let gd = gpuImages.take(imageRows.map { $0.k })\n"
    "            func f3(_ x: Float?) -> String { x.map { String(format: \"%.3f\", $0) } ?? \"na\" }\n"
    "            tgLog(imageRows.map { r in\n"
    "                String(format: \"perfimg phase=%@ k=%d t=%.4f dt_ms=%.3f gpu_ms=%@ lentille=%@ histoire=%@\", phase, r.k, r.now, r.dt * 1000,\n"
    "                       gd[r.k].map { String(format: \"%.3f\", $0 * 1000) } ?? \"na\", f3(r.lens), f3(r.story))\n"
    "            }.joined(separator: \"\\n\"))\n"
    "        }\n"
    "        imageRows.removeAll(keepingCapacity: true)\n")
rep("                   w: target.width, h: target.height)\n",
    "                   w: target.width, h: target.height, lens: director.lastStory?.lensTime, story: director.lastStory?.time)\n")
open(p, "w", encoding="utf-8").write(s)
print("edit_mesure.py : 6 remplacements appliqués à %s" % p)
