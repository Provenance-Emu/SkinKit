//
//  TVBezelRoomLightPassesTests.swift
//  SkinKitBezels
//
//  The sizes the room-light preset's passes should run at.
//

import CoreGraphics
import Testing
@testable import SkinKitBezels

@Suite("TVBezelRoomLightPasses")
struct TVBezelRoomLightPassesTests {
    private let share = CGSize(width: 0.504, height: 0.672)

    @Test("The ambient passes are halved in turn and the picture keeps the tube's size")
    func plan() throws {
        let passes = try #require(TVBezelRoomLightPasses.plan(tubeOverScene: share))
        #expect(passes.map(\.index) == [0, 1, 2, 3])
        #expect(passes.map(\.alias) == [nil, "avglum_pass", "ambi_temporal_pass", "OriginalFake"])
        #expect(passes[0 ... 2].allSatisfy { $0.scale == .source(0.5) && !$0.readsOnlyTheOriginal })
        #expect(passes[3].scale == .viewport(width: 0.504, height: 0.672))
        #expect(passes[3].readsOnlyTheOriginal)
        #expect(passes.count < TVBezelRoomLightPasses.minimumPassCount)
    }

    @Test("A tube larger than the scene, or with no area, is not planned")
    func refusesBadShares() {
        #expect(TVBezelRoomLightPasses.plan(tubeOverScene: CGSize(width: 1.2, height: 0.5)) == nil)
        #expect(TVBezelRoomLightPasses.plan(tubeOverScene: .zero) == nil)
        #expect(TVBezelRoomLightPasses.plan(tubeOverScene: CGSize(width: 1, height: 1)) != nil)
    }

    @Test("The tube's share comes from the scene's geometry")
    func tubeOverScene() throws {
        let scene = TVBezelScene(key: "k", tubeRect: CGRect(x: 480, y: 180, width: 960, height: 720),
                                 presetID: TVBezelShader.ambientID, values: [:], borderPNG: nil,
                                 canvas: CGSize(width: 1920, height: 1080))
        let share = try #require(TVBezelRoomLightPasses.tubeOverScene(scene))
        #expect(abs(share.width - 0.5) < 1e-12)
        #expect(abs(share.height - 720.0 / 1080.0) < 1e-12)

        let empty = TVBezelScene(key: "k", tubeRect: .zero, presetID: TVBezelShader.ambientID, values: [:],
                                 borderPNG: nil, canvas: CGSize(width: 1920, height: 1080))
        #expect(TVBezelRoomLightPasses.tubeOverScene(empty) == nil)
    }

    @Test("The tube texture is the viewport share, rounded, and never empty")
    func tubeSize() {
        let size = TVBezelRoomLightPasses.tubeSize(viewport: CGSize(width: 2868, height: 1320), tubeOverScene: share)
        #expect(size.width == 1445)
        #expect(size.height == 887)
        let tiny = TVBezelRoomLightPasses.tubeSize(viewport: CGSize(width: 1, height: 1),
                                                   tubeOverScene: CGSize(width: 0.1, height: 0.1))
        #expect(tiny.width == 1)
        #expect(tiny.height == 1)
    }
}
