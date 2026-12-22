import Foundation
#if canImport(PDFKit)
    import PDFKit
#endif
import SwiftDuet
import Testing
@testable import DuetPaint

private let red = RGB(r: 255, g: 0, b: 0)
private let blue = RGB(r: 0, g: 0, b: 255)
private let none = Modifiers()

/// User settings that live only in memory, so that the tests neither read nor change the application's.
@MainActor
private func memoryOnly() -> UserSettings {
    UserSettings(appKit: nil, win32: nil, linux: nil)
}

/// Presses, drags through some points and releases.
@MainActor
private func gesture(_ model: PaintModel, _ points: [(Int, Int)], modifiers: Modifiers = none) {
    let first = points[0]
    model.press(at: IntPoint(x: first.0, y: first.1), modifiers: modifiers)
    for point in points.dropFirst() {
        model.drag(to: IntPoint(x: point.0, y: point.1), modifiers: modifiers)
    }
    let last = points[points.count - 1]
    model.release(at: IntPoint(x: last.0, y: last.1), modifiers: modifiers)
}

@Suite struct BitmapTests {
    @Test func startsWhite() {
        let bitmap = Bitmap(width: 4, height: 3)
        #expect(bitmap[0, 0] == .white)
        #expect(bitmap[3, 2] == .white)
        #expect(bitmap.pixels.count == 4 * 3 * 4)
    }

    @Test func drawingClipsToTheImage() {
        var bitmap = Bitmap(width: 10, height: 10)
        bitmap.line(from: IntPoint(x: -5, y: 5), to: IntPoint(x: 20, y: 5), brush: Brush(size: 1, shape: .square), color: red)
        #expect(bitmap[0, 5] == red)
        #expect(bitmap[9, 5] == red)
        #expect(bitmap[5, 4] == .white)
    }

    @Test func thickRoundBrushIsADisc() {
        var bitmap = Bitmap(width: 21, height: 21)
        bitmap.stamp(Brush(size: 9, shape: .round), at: IntPoint(x: 10, y: 10), color: red)
        #expect(bitmap[10, 10] == red)
        #expect(bitmap[6, 10] == red)
        #expect(bitmap[14, 10] == red)
        #expect(bitmap[6, 6] == .white)
    }

    @Test func floodFillStopsAtBoundaries() {
        var bitmap = Bitmap(width: 10, height: 10)
        for y in 0 ..< 10 { bitmap.set(x: 5, y: y, to: .black) }
        bitmap.floodFill(from: IntPoint(x: 0, y: 0), color: red)
        #expect(bitmap[0, 0] == red)
        #expect(bitmap[4, 9] == red)
        #expect(bitmap[5, 3] == .black)
        #expect(bitmap[6, 3] == .white)
    }

    @Test func filledPolygonCoversItsInside() {
        var bitmap = Bitmap(width: 20, height: 20)
        let square = [DoublePoint(x: 5, y: 5), DoublePoint(x: 14, y: 5), DoublePoint(x: 14, y: 14), DoublePoint(x: 5, y: 14)]
        bitmap.fillPolygon(square, color: red)
        #expect(bitmap[5, 5] == red)
        #expect(bitmap[10, 10] == red)
        #expect(bitmap[2, 10] == .white)
        #expect(bitmap[17, 10] == .white)
    }

    @Test func differencesFindTheChangedRectangle() {
        let before = Bitmap(width: 10, height: 10)
        var after = before
        after.set(x: 2, y: 3, to: red)
        after.set(x: 6, y: 7, to: red)
        #expect(after.differences(from: before) == IntRect(x: 2, y: 3, width: 5, height: 5))
        #expect(before.differences(from: before) == nil)
    }
}

@Suite struct ImageFileTests {
    @Test func roundTrips() throws {
        var bitmap = Bitmap(width: 7, height: 5)
        bitmap.set(x: 3, y: 2, to: red)
        bitmap.set(x: 6, y: 4, to: blue)
        let decoded = try ImageFile.decode(ImageFile.encode(bitmap))
        #expect(decoded == bitmap)
    }

    @Test func headerHasHeightThenWidth() {
        let data = ImageFile.encode(Bitmap(width: 300, height: 2))
        #expect(Array(data.prefix(4)) == [2, 0, 44, 1])
        #expect(data.count == 4 + 300 * 2 * 3)
    }

    @Test func refusesTruncatedFiles() {
        var data = ImageFile.encode(Bitmap(width: 4, height: 4))
        data.removeLast()
        #expect(throws: ImageFile.Failure.wrongLength) { try ImageFile.decode(data) }
        #expect(throws: ImageFile.Failure.wrongLength) { try ImageFile.decode(Data([1, 0])) }
    }

    @Test func refusesEmptyImages() {
        #expect(throws: ImageFile.Failure.unsupportedSize) { try ImageFile.decode(Data([0, 0, 5, 0])) }
    }
}

@MainActor
@Suite struct PaintModelTests {
    @Test func brushStrokePaintsAndUndoRestores() {
        let model = PaintModel(width: 50, height: 50)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.pencil)
        gesture(model, [(5, 5), (20, 5)])
        #expect(model.bitmap[12, 5] == red)
        #expect(model.isModified)
        #expect(model.canUndo)
        model.undo()
        #expect(model.bitmap[12, 5] == .white)
        #expect(model.canRedo)
        model.redo()
        #expect(model.bitmap[12, 5] == red)
    }

    @Test func clickThatPaintsNothingIsNotAnUndoStep() {
        let model = PaintModel(width: 20, height: 20)
        model.settings.selectPrimary(.white)
        model.settings.selectTool(.bucket)
        gesture(model, [(3, 3)])
        #expect(!model.canUndo)
        #expect(!model.isModified)
    }

    @Test func rectangleShowsThePreviewWhileDragging() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectStrokeWidth(1)
        model.settings.selectTool(.rectangle)
        model.press(at: IntPoint(x: 10, y: 10), modifiers: none)
        model.drag(to: IntPoint(x: 40, y: 40), modifiers: none)
        #expect(model.bitmap[40, 10] == red)
        model.drag(to: IntPoint(x: 20, y: 20), modifiers: none)
        #expect(model.bitmap[40, 10] == .white)
        #expect(model.bitmap[20, 10] == red)
        model.release(at: IntPoint(x: 20, y: 20), modifiers: none)
        #expect(model.bitmap[10, 20] == red)
        #expect(model.bitmap[15, 15] == .white)
    }

    @Test func shiftMakesASquare() {
        #expect(PaintModel.constrained(.rectangle, from: IntPoint(x: 10, y: 10), to: IntPoint(x: 30, y: 15)) == IntPoint(x: 30, y: 30))
        #expect(PaintModel.constrained(.oval, from: IntPoint(x: 10, y: 10), to: IntPoint(x: 4, y: 30)) == IntPoint(x: -10, y: 30))
    }

    @Test func shiftSnapsLinesTo45Degrees() {
        #expect(PaintModel.constrained(.line, from: IntPoint(x: 0, y: 0), to: IntPoint(x: 40, y: 3)) == IntPoint(x: 40, y: 0))
        #expect(PaintModel.constrained(.line, from: IntPoint(x: 0, y: 0), to: IntPoint(x: 3, y: 40)) == IntPoint(x: 0, y: 40))
        #expect(PaintModel.constrained(.line, from: IntPoint(x: 0, y: 0), to: IntPoint(x: 30, y: 25)) == IntPoint(x: 30, y: 30))
    }

    @Test func filledOvalIsFilledInside() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledOval)
        gesture(model, [(10, 10), (49, 39)])
        #expect(model.bitmap[30, 25] == red)
        #expect(model.bitmap[10, 10] == .white)
    }

    @Test func draggingTheSelectionMovesOnlyItsFrame() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(10, 10), (19, 19)])
        model.settings.selectTool(.select)
        gesture(model, [(5, 5), (25, 25)])
        #expect(model.selection?.bounds == IntRect(x: 5, y: 5, width: 21, height: 21))
        let before = model.bitmap
        gesture(model, [(12, 12), (42, 12)])
        #expect(model.selection?.bounds == IntRect(x: 35, y: 5, width: 21, height: 21))
        #expect(model.bitmap == before)
    }

    @Test func altMovesThePixelsAndLeavesTheSecondaryColourBehind() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(10, 10), (19, 19)])
        model.settings.selectTool(.select)
        gesture(model, [(5, 5), (25, 25)])
        gesture(model, [(12, 12), (42, 12)], modifiers: Modifiers(alt: true))
        #expect(model.selection?.bounds == IntRect(x: 35, y: 5, width: 21, height: 21))
        #expect(model.bitmap[15, 15] == .white)
        #expect(model.bitmap[45, 15] == red)
        model.undo()
        #expect(model.bitmap[15, 15] == red)
        #expect(model.bitmap[45, 15] == .white)
    }

    @Test func shiftCopiesTheSelection() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(10, 10), (19, 19)])
        model.settings.selectTool(.select)
        gesture(model, [(5, 5), (25, 25)])
        gesture(model, [(12, 12), (42, 12)], modifiers: Modifiers(shift: true))
        #expect(model.bitmap[15, 15] == red)
        #expect(model.bitmap[45, 15] == red)
    }

    @Test func lassoSelectsOnlyItsInside() throws {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(0, 0), (59, 59)])
        model.settings.selectTool(.lasso)
        gesture(model, [(10, 10), (30, 10), (30, 30), (10, 30)])
        let selection = try #require(model.selection)
        #expect(selection.contains(IntPoint(x: 20, y: 20)))
        #expect(!selection.contains(IntPoint(x: 40, y: 40)))
        gesture(model, [(20, 20), (20 + 25, 20)], modifiers: Modifiers(alt: true))
        // The lasso's inside was cleared where it was, but what is outside it was not.
        #expect(model.bitmap[15, 15] == .white)
        #expect(model.bitmap[5, 5] == red)
    }

    @Test func polygonClosesWithADoubleClick() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledPolygon)
        for point in [(10, 10), (50, 10), (50, 50)] {
            model.press(at: IntPoint(x: point.0, y: point.1), modifiers: none)
            model.release(at: IntPoint(x: point.0, y: point.1), modifiers: none)
        }
        model.press(at: IntPoint(x: 50, y: 50), modifiers: none, clickCount: 2)
        #expect(model.bitmap[40, 20] == red)
        #expect(model.bitmap[15, 40] == .white)
        #expect(model.canUndo)
    }

    @Test func escapeGivesUpThePolygon() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.polygon)
        model.press(at: IntPoint(x: 10, y: 10), modifiers: none)
        model.press(at: IntPoint(x: 50, y: 10), modifiers: none)
        model.cancel()
        #expect(model.bitmap == Bitmap(width: 60, height: 60))
        #expect(!model.canUndo)
    }

    @Test func newDocumentResetsEverything() {
        let model = PaintModel(width: 30, height: 30)
        model.settings.selectTool(.pencil)
        gesture(model, [(1, 1), (5, 5)])
        model.newDocument(width: 100, height: 80)
        #expect(model.bitmap.width == 100 && model.bitmap.height == 80)
        #expect(!model.isModified && !model.canUndo)
    }

    @Test func savesAndLoads() throws {
        let model = PaintModel(width: 30, height: 20)
        model.settings.selectPrimary(blue)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(2, 2), (10, 10)])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).dpaint")
        defer { try? FileManager.default.removeItem(at: url) }
        try model.save(to: url)
        #expect(!model.isModified)
        #expect(model.name == url.lastPathComponent)

        let other = PaintModel()
        try other.load(from: url)
        #expect(other.bitmap == model.bitmap)
    }

    @Test func observersLearnWhatWasPainted() {
        final class Recorder: PaintModelObserver {
            var area: IntRect?
            var finished = 0
            func paintModel(_ model: PaintModel, didPaint area: IntRect) { self.area = self.area.union(area) }
            func paintModelDidFinishGesture(_ model: PaintModel) { finished += 1 }
        }
        let model = PaintModel(width: 50, height: 50)
        let recorder = Recorder()
        model.addObserver(recorder)
        model.settings.selectTool(.pencil)
        gesture(model, [(10, 10), (20, 10)])
        let area = recorder.area
        #expect(area != nil)
        #expect(area!.contains(IntPoint(x: 15, y: 10)))
        #expect(recorder.finished == 1)
    }
}

@Suite struct PaletteTests {
    @Test func hasSixtyFourDistinctColours() {
        #expect(Palette.colors.count == 64)
        #expect(Set(Palette.colors).count == 64)
        #expect(Palette.colors.contains(.black))
        #expect(Palette.colors.contains(.white))
    }

    @Test func hexRoundTrips() {
        #expect(RGB(hex: "#ff0080") == RGB(r: 255, g: 0, b: 128))
        #expect(RGB(r: 1, g: 2, b: 3).hex == "#010203")
        #expect(RGB(hex: "nonsense") == nil)
    }
}

@Suite struct BitmapFontTests {
    private func inked(_ bitmap: Bitmap) -> Int {
        stride(from: 0, to: bitmap.pixels.count, by: 4).filter { bitmap.pixels[$0] == 0 }.count
    }

    @Test func spaceHasNoPixelsAndLettersHaveSome() {
        var space = Bitmap(width: BitmapFont.width, height: BitmapFont.height)
        space.drawText([" "], at: IntPoint(x: 0, y: 0), color: .black)
        #expect(inked(space) == 0)
        var letter = Bitmap(width: BitmapFont.width, height: BitmapFont.height)
        letter.drawText(["A"], at: IntPoint(x: 0, y: 0), color: .black)
        #expect(inked(letter) > 10)
    }

    @Test func accentedLettersAndUnknownCharactersAreDrawn() {
        var accented = Bitmap(width: BitmapFont.width, height: BitmapFont.height)
        accented.drawText(["ç"], at: IntPoint(x: 0, y: 0), color: .black)
        #expect(inked(accented) > 10)
        // A character that the font doesn't have is a question mark.
        #expect(BitmapFont.rows(for: "€") == BitmapFont.rows(for: "?"))
    }

    @Test func eachCharacterTakesACellAndClipsToTheImage() {
        let (w, h) = (BitmapFont.width, BitmapFont.height)
        var bitmap = Bitmap(width: 100, height: 100)
        let area = bitmap.drawText(["HH", "H"], at: IntPoint(x: 10, y: 10), color: red)
        #expect(area == IntRect(x: 10, y: 10, width: 2 * w, height: 2 * h))
        #expect(bitmap[0, 0] == .white)
    }
}

@MainActor
@Suite struct TextToolTests {
    @Test func typingDrawsAndBackspaceErases() {
        let model = PaintModel(width: 200, height: 100)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.text)
        model.press(at: IntPoint(x: 10, y: 10), modifiers: none)
        model.release(at: IntPoint(x: 10, y: 10), modifiers: none)
        let (w, h) = (BitmapFont.width, BitmapFont.height)
        #expect(model.caret == IntRect(x: 10, y: 10, width: w, height: h))
        model.typeText("Hi")
        #expect(model.caret == IntRect(x: 10 + 2 * w, y: 10, width: w, height: h))
        #expect(model.bitmap != Bitmap(width: 200, height: 100))
        model.deleteBackward()
        model.deleteBackward()
        #expect(model.bitmap == Bitmap(width: 200, height: 100))
        model.typeText("a\nb")
        #expect(model.caret == IntRect(x: 10 + w, y: 10 + h, width: w, height: h))
    }

    @Test func aSessionIsOneUndoStepAndEndsWithEscape() {
        let model = PaintModel(width: 200, height: 100)
        model.settings.selectTool(.text)
        model.press(at: IntPoint(x: 5, y: 5), modifiers: none)
        model.typeText("Olá")
        #expect(!model.canUndo)
        model.cancel()
        #expect(model.caret == nil)
        #expect(model.canUndo)
        model.undo()
        #expect(model.bitmap == Bitmap(width: 200, height: 100))
    }

    @Test func clickingElsewhereStartsAnotherLine() {
        let model = PaintModel(width: 200, height: 100)
        model.settings.selectTool(.text)
        model.press(at: IntPoint(x: 5, y: 5), modifiers: none)
        model.typeText("a")
        model.press(at: IntPoint(x: 50, y: 30), modifiers: none)
        #expect(model.caret == IntRect(x: 50, y: 30, width: BitmapFont.width, height: BitmapFont.height))
        #expect(model.canUndo)
    }
}

@MainActor
@Suite struct ColoursAndDocumentsTests {
    @Test func aFilledShapeHasThePrimaryInsideAndTheSecondaryBorder() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectSecondary(blue)
        model.settings.selectStrokeWidth(4)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(10, 10), (49, 39)])
        #expect(model.bitmap[30, 25] == red)
        #expect(model.bitmap[10, 25] == blue)
        #expect(model.bitmap[30, 10] == blue)
        #expect(model.bitmap[30, 15] == red)
        #expect(model.bitmap[5, 5] == .white)
    }

    @Test func theFillOfAShapeNeverGoesOutsideItsBorder() {
        for tool in [Tool.filledOval, .filledRoundedRectangle] {
            for size in 6 ... 24 {
                let model = PaintModel(width: 40, height: 40)
                model.settings.selectPrimary(red)
                model.settings.selectSecondary(blue)
                model.settings.selectStrokeWidth(1)
                model.settings.selectTool(tool)
                gesture(model, [(5, 5), (4 + size, 4 + size)])
                // Walking in from each side, the first pixel that isn't white must be the border.
                for y in 5 ..< 5 + size {
                    let row = (0 ..< 40).map { model.bitmap[$0, y] }
                    #expect(row.first { $0 != .white } != red, "\(tool) \(size) row \(y)")
                    #expect(row.last { $0 != .white } != red, "\(tool) \(size) row \(y)")
                }
            }
        }
    }

    @Test func anOutlineHasOnlyThePrimaryColour() {
        for tool in [Tool.rectangle, .roundedRectangle, .oval] {
            let model = PaintModel(width: 60, height: 60)
            model.settings.selectPrimary(red)
            model.settings.selectSecondary(blue)
            model.settings.selectStrokeWidth(2)
            model.settings.selectTool(tool)
            gesture(model, [(10, 10), (49, 39)])
            #expect(model.bitmap[30, 25] == .white, "\(tool)")
            #expect(model.bitmap[10, 25] == red, "\(tool)")
            #expect(!(0 ..< 60).contains { x in (0 ..< 60).contains { model.bitmap[x, $0] == blue } }, "\(tool)")
        }
    }

    @Test func aFreeformOutlineAndAPolygonHaveThePrimaryColour() {
        let freeform = PaintModel(width: 60, height: 60)
        freeform.settings.selectPrimary(red)
        freeform.settings.selectSecondary(blue)
        freeform.settings.selectTool(.freeform)
        gesture(freeform, [(10, 10), (40, 10), (40, 40), (10, 40)])
        #expect(freeform.bitmap[25, 10] == red)
        #expect(freeform.bitmap[25, 25] == .white)

        let polygon = PaintModel(width: 60, height: 60)
        polygon.settings.selectPrimary(red)
        polygon.settings.selectSecondary(blue)
        polygon.settings.selectTool(.polygon)
        for (x, y) in [(10, 10), (40, 10), (40, 40)] {
            polygon.press(at: IntPoint(x: x, y: y), modifiers: none)
            polygon.release(at: IntPoint(x: x, y: y), modifiers: none)
        }
        polygon.press(at: IntPoint(x: 40, y: 40), modifiers: none, clickCount: 2)
        polygon.release(at: IntPoint(x: 40, y: 40), modifiers: none)
        #expect(polygon.bitmap[25, 10] == red)
        #expect(!(0 ..< 60).contains { x in (0 ..< 60).contains { polygon.bitmap[x, $0] == blue } })
    }

    @Test func theRightButtonSwapsTheColours() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectSecondary(blue)
        model.settings.selectTool(.pencil)
        model.press(at: IntPoint(x: 5, y: 5), modifiers: none, secondaryButton: true)
        model.release(at: IntPoint(x: 5, y: 5), modifiers: none)
        #expect(model.bitmap[5, 5] == blue)
        model.press(at: IntPoint(x: 8, y: 5), modifiers: none)
        model.release(at: IntPoint(x: 8, y: 5), modifiers: none)
        #expect(model.bitmap[8, 5] == red)
        model.settings.selectStrokeWidth(1)
        model.settings.selectTool(.filledRectangle)
        model.press(at: IntPoint(x: 20, y: 20), modifiers: none, secondaryButton: true)
        model.drag(to: IntPoint(x: 40, y: 40), modifiers: none)
        model.release(at: IntPoint(x: 40, y: 40), modifiers: none)
        #expect(model.bitmap[30, 30] == blue)
        #expect(model.bitmap[20, 30] == red)
    }

    @Test func theEraserLeavesTheSecondaryColour() {
        let model = PaintModel(width: 40, height: 40)
        model.settings.selectSecondary(blue)
        model.settings.selectTool(.eraser)
        gesture(model, [(20, 20), (20, 20)])
        #expect(model.bitmap[20, 20] == blue)
    }

    @Test func theSecondaryColourIsTransparentWhenCopying() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(20, 40), (29, 49)])
        model.settings.selectPrimary(blue)
        gesture(model, [(10, 10), (19, 19)])
        model.settings.selectTool(.select)
        // The selection holds the blue square and white around it; the red square is 30 pixels below.
        gesture(model, [(5, 5), (24, 24)])
        gesture(model, [(12, 12), (12, 42)], modifiers: Modifiers(shift: true))
        #expect(model.bitmap[15, 45] == blue)
        // The white of the copy did not cover the red square that it falls on, and the original stays.
        #expect(model.bitmap[24, 44] == red)
        #expect(model.bitmap[15, 15] == blue)
    }

    @Test func movingASelectionFillsItsPlaceWithTheSecondaryColour() {
        let model = PaintModel(width: 60, height: 60)
        model.settings.selectPrimary(red)
        model.settings.selectSecondary(blue)
        model.settings.selectTool(.filledRectangle)
        gesture(model, [(10, 10), (19, 19)])
        model.settings.selectTool(.select)
        gesture(model, [(10, 10), (19, 19)])
        gesture(model, [(12, 12), (42, 12)], modifiers: Modifiers(alt: true))
        #expect(model.bitmap[15, 15] == blue)
        #expect(model.bitmap[45, 15] == red)
    }

    @Test func clearingASelectionUsesTheSecondaryColour() {
        let model = PaintModel(width: 40, height: 40)
        model.settings.selectSecondary(blue)
        model.settings.selectTool(.select)
        gesture(model, [(5, 5), (20, 20)])
        model.clearSelection()
        #expect(model.bitmap[10, 10] == blue)
    }

    @Test func documentsShareTheSettingsAndKeepTheirOwnImages() {
        let settings = PaintSettings()
        let first = PaintModel(width: 30, height: 30, settings: settings)
        let second = PaintModel(width: 30, height: 30, name: "other", settings: settings)
        settings.selectPrimary(red)
        settings.selectTool(.pencil)
        gesture(first, [(3, 3), (3, 3)])
        #expect(first.bitmap[3, 3] == red)
        #expect(second.bitmap[3, 3] == .white)
        #expect(first.canUndo && !second.canUndo)
        gesture(second, [(4, 4), (4, 4)])
        #expect(second.bitmap[4, 4] == red)
        #expect(second.name == "other")
    }

    @Test func changingTheToolEndsAPolygonInEveryDocument() {
        let settings = PaintSettings()
        let first = PaintModel(width: 40, height: 40, settings: settings)
        let second = PaintModel(width: 40, height: 40, settings: settings)
        settings.selectTool(.polygon)
        first.press(at: IntPoint(x: 5, y: 5), modifiers: none)
        second.press(at: IntPoint(x: 6, y: 6), modifiers: none)
        settings.selectTool(.pencil)
        first.press(at: IntPoint(x: 20, y: 20), modifiers: none)
        first.release(at: IntPoint(x: 20, y: 20), modifiers: none)
        #expect(first.bitmap[20, 20] == .black)
        #expect(second.bitmap == Bitmap(width: 40, height: 40))
    }

    @Test func aPristineDocumentIsOneNothingChanged() {
        let model = PaintModel(width: 20, height: 20)
        #expect(model.isPristine)
        model.settings.selectTool(.pencil)
        gesture(model, [(1, 1), (5, 5)])
        #expect(!model.isPristine)
    }

    @Test func newDocumentsAreNamedApartAndShareTheSettings() throws {
        let delegate = AppDelegate(userSettings: memoryOnly())
        delegate.documentWindow(try #require(delegate.activeDocument), wantsToShow: PaintModel(settings: delegate.settings))
        #expect(delegate.documents.count == 2)
        #expect(delegate.documents[0].model.settings === delegate.documents[1].model.settings)
    }

    @Test func theFilesOfTheLaunchReplaceTheNewImageAndOpenOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.dpaint")
        let second = directory.appendingPathComponent("second.dpaint")
        try ImageFile.encode(Bitmap(width: 20, height: 10)).write(to: first)
        try ImageFile.encode(Bitmap(width: 30, height: 10)).write(to: second)

        let delegate = AppDelegate(userSettings: memoryOnly())
        delegate.open(urls: [first, second, first])
        #expect(delegate.documents.map(\.model.fileURL) == [first, second])
        #expect(delegate.documents.map(\.model.bitmap.width) == [20, 30])
        #expect(delegate.activeDocument === delegate.documents[1])
    }

    @Test func aFileThatIsNotAnImageLeavesTheNewImage() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).dpaint")
        try Data([1]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let delegate = AppDelegate(userSettings: memoryOnly())
        delegate.open(urls: [file])
        #expect(delegate.documents.count == 1)
        #expect(delegate.documents[0].model.isPristine)
        #expect(delegate.documents[0].notice.contains("is not a DuetPaint image"))
    }
}

@MainActor
@Suite struct UserSettingsTests {
    @Test func theToolAndTheColoursAreSavedAndRestored() {
        let userSettings = memoryOnly()
        let delegate = AppDelegate(userSettings: userSettings)
        delegate.settings.selectTool(.filledOval)
        delegate.settings.selectPrimary(red)
        delegate.settings.selectSecondary(blue)
        #expect(userSettings["tool"] == "filledOval")
        #expect(userSettings["primaryColor"] == "#ff0000")
        #expect(userSettings["secondaryColor"] == "#0000ff")

        let next = AppDelegate(userSettings: userSettings)
        #expect(next.settings.tool == .filledOval)
        #expect(next.settings.primary == red)
        #expect(next.settings.secondary == blue)
    }

    @Test func valuesThatAreNotValidAreIgnored() {
        let userSettings = memoryOnly()
        userSettings["tool"] = "chisel"
        userSettings["primaryColor"] = 12
        let delegate = AppDelegate(userSettings: userSettings)
        #expect(delegate.settings.tool == .brush)
        #expect(delegate.settings.primary == .black)
    }

    @Test func theFirstDocumentOpensWhereTheLastOneMoved() throws {
        let userSettings = memoryOnly()
        #expect(AppDelegate(userSettings: userSettings).documents[0].position == nil)
        let delegate = AppDelegate(userSettings: userSettings)
        delegate.documentWindow(delegate.documents[0], didMoveTo: Point(x: 120, y: 80))
        #expect(userSettings["documentWindow.x"] == 120.0)
        #expect(AppDelegate(userSettings: userSettings).documents[0].position == Point(x: 120, y: 80))
    }

    @Test func aPositionSavedAsTextIsRead() {
        // As Windows's registry gives a `Double` back.
        let userSettings = memoryOnly()
        userSettings["documentWindow.x"] = "12.5"
        userSettings["documentWindow.y"] = "40.0"
        #expect(AppDelegate(userSettings: userSettings).documents[0].position == Point(x: 12.5, y: 40))
    }
}

@MainActor
@Suite struct MenuBarTests {
    /// The item of a menu of the menu bar, found by their titles.
    private func item(_ title: String, in menu: String, of delegate: AppDelegate) throws -> MenuItem {
        let bar = try #require(delegate.menuBar)
        let found = try #require(bar.menus.first { $0.title == menu })
        return try #require(found.items.first { $0.title == title })
    }

    @Test func undoAndRedoFollowTheHistory() throws {
        let delegate = AppDelegate(userSettings: memoryOnly())
        #expect(try !item("&Undo", in: "&Edit", of: delegate).isEnabled)
        #expect(try !item("&Redo", in: "&Edit", of: delegate).isEnabled)
        delegate.documents[0].model.settings.selectTool(.pencil)
        gesture(delegate.documents[0].model, [(1, 1), (5, 5)])
        #expect(try item("&Undo", in: "&Edit", of: delegate).isEnabled)
        delegate.documents[0].model.undo()
        #expect(try item("&Redo", in: "&Edit", of: delegate).isEnabled)
    }

    @Test func theToolAndTheStrokeAreChecked() throws {
        let delegate = AppDelegate(userSettings: memoryOnly())
        delegate.documents[0].model.settings.selectTool(.oval)
        let tools = try #require(delegate.menuBar?.menus.first { $0.title == "&Tools" })
        #expect(tools.items.filter(\.isChecked).map(\.title) == ["Oval"])
        let stroke = try #require(tools.items.last?.submenu)
        #expect(stroke.items.filter(\.isChecked).map(\.title) == ["\(delegate.settings.strokeWidth) px"])
    }

    @Test func theStrokeIsOnlyForTheToolsThatDrawLines() throws {
        let delegate = AppDelegate(userSettings: memoryOnly())
        func strokeIsEnabled() throws -> Bool {
            let tools = try #require(delegate.menuBar?.menus.first { $0.title == "&Tools" })
            return try #require(tools.items.first { $0.submenu?.title == "&Stroke" }).isEnabled
        }
        for tool in [Tool.hand, .text, .bucket, .pencil] {
            delegate.documents[0].model.settings.selectTool(tool)
            #expect(try !strokeIsEnabled(), "\(tool)")
        }
        for tool in [Tool.brush, .eraser, .spray, .line, .oval, .polygon, .filledOval, .filledPolygon] {
            delegate.documents[0].model.settings.selectTool(tool)
            #expect(try strokeIsEnabled(), "\(tool)")
        }
    }

    @Test func everyToolIsListedAndClearingNeedsASelection() throws {
        let delegate = AppDelegate(userSettings: memoryOnly())
        let tools = try #require(delegate.menuBar?.menus.first { $0.title == "&Tools" })
        #expect(tools.items.filter { !$0.isSeparator && $0.submenu == nil }.count == Tool.allCases.count)
        #expect(try !item("C&lear Selection", in: "&Edit", of: delegate).isEnabled)
    }
}

@Suite struct ImagePDFTests {
    /// The text of a document, in which each byte is a character.
    private func text(of pdf: Data) -> String {
        String(decoding: pdf.map { $0 < 128 ? $0 : UInt8(ascii: "?") }, as: UTF8.self)
    }

    @Test func theTableSaysWhereEachObjectStarts() throws {
        let pdf = ImagePDF.document(of: Bitmap(width: 30, height: 20))
        let text = text(of: pdf)
        #expect(text.hasPrefix("%PDF-1.4\n"))
        #expect(text.hasSuffix("%%EOF\n"))

        let start = try #require(Int(text.components(separatedBy: "startxref\n")[1].prefix { $0.isNumber }))
        let bytes = [UInt8](pdf)
        #expect(String(decoding: bytes[start ..< start + 4], as: UTF8.self) == "xref")

        let entries = text.components(separatedBy: "0000000000 65535 f \n")[1].split(separator: "\n").prefix(5)
        for (index, entry) in entries.enumerated() {
            let offset = try #require(Int(entry.prefix(10)))
            let header = "\(index + 1) 0 obj"
            #expect(String(decoding: bytes[offset ..< offset + header.utf8.count], as: UTF8.self) == header)
        }
    }

    @Test func aLargeImageKeepsItsPixels() {
        var bitmap = Bitmap(width: 1300, height: 2)
        bitmap.set(x: 1, y: 0, to: red)
        #expect(ImagePDF.enlargement(of: bitmap) == 1)
        let pdf = ImagePDF.document(of: bitmap)
        #expect(text(of: pdf).contains("/Width 1300 /Height 2 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Interpolate false"))
        #expect(pdf.range(of: Data(bitmap.rgb)) != nil)
    }

    @Test func aSmallImageIsEnlargedPixelByPixel() {
        var bitmap = Bitmap(width: 3, height: 2)
        bitmap.set(x: 1, y: 0, to: red)
        #expect(ImagePDF.enlargement(of: bitmap) == 400)
        #expect(text(of: ImagePDF.document(of: bitmap)).contains("/Width 1200 /Height 800 "))

        let enlarged = ImagePDF.enlarged(bitmap, by: 2)
        let w: [UInt8] = [255, 255, 255]
        let r: [UInt8] = [255, 0, 0]
        let first = w + w + r + r + w + w
        let second = w + w + w + w + w + w
        #expect(enlarged == first + first + second + second)
    }

    @Test func theImageFillsAnA4PageWithinItsMargins() {
        let portrait = text(of: ImagePDF.document(of: Bitmap(width: 100, height: 200)))
        #expect(portrait.contains("/MediaBox [0 0 595 842]"))
        // 757 points of height allow 378.5 of width, centred.
        #expect(portrait.contains("q 378.5 0 0 757 108.25 42.5 cm /Image Do Q"))

        let landscape = text(of: ImagePDF.document(of: Bitmap(width: 200, height: 100)))
        #expect(landscape.contains("/MediaBox [0 0 842 595]"))
        #expect(ImagePDF.isLandscape(Bitmap(width: 200, height: 100)))
        #expect(!ImagePDF.isLandscape(Bitmap(width: 100, height: 100)))
    }

    #if canImport(PDFKit)
        @Test func pdfKitReadsOnePage() throws {
            let document = try #require(PDFDocument(data: ImagePDF.document(of: Bitmap(width: 64, height: 48))))
            #expect(document.pageCount == 1)
            #expect(document.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 842, height: 595))
        }
    #endif
}

@MainActor
@Suite struct HoverTicketTests {
    @Test func thereIsNoTicketBeforeAToolWindow() {
        #expect(!HoverTicket().spend())
    }

    @Test func oneTicketIsSpentOnceHoweverManyWereGained() {
        let ticket = HoverTicket()
        ticket.gain()
        ticket.gain()
        #expect(ticket.spend())
        #expect(!ticket.spend())
    }
}
