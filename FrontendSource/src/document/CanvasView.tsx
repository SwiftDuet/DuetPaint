import { memo, useEffect, useRef, type PointerEvent } from "react"
import { DocumentWindow, type SelectionInfo, type Tool } from "../bridge/DocumentWindow"
import { applyFrame } from "./frames"

export interface Pixel {
  readonly x: number
  readonly y: number
}

interface Props {
  readonly tool: Tool
  /** The width in pixels of what the tool touches, for the cursor; 0 for none. */
  readonly footprint: number
  readonly width: number
  readonly height: number
  readonly zoom: number
  readonly selection: SelectionInfo | null
  readonly outline: readonly number[]
  /** The cell of the next character, while text is being typed. */
  readonly caret: SelectionInfo | null
  readonly onHover: (pixel: Pixel | null) => void
  readonly onZoomStep: (direction: 1 | -1) => void
}

/** What a press on the image started: painting, which Swift does, or scrolling the view, which is the page's. */
type Drag = { readonly kind: "paint" } | { readonly kind: "pan"; x: number; y: number; left: number; top: number }

/**
 * The image, the selection around it and the cursor.
 *
 * It paints nothing. Swift sends the pixels, which the canvas shows enlarged, and receives each mouse event in
 * pixels of the image.
 */
export const CanvasView = memo(function CanvasView(props: Props) {
  const { tool, footprint, width, height, zoom, selection, outline, caret, onHover, onZoomStep } = props
  const canvas = useRef<HTMLCanvasElement>(null)
  const viewport = useRef<HTMLDivElement>(null)
  const indicator = useRef<HTMLDivElement>(null)
  const typing = useRef<HTMLTextAreaElement>(null)
  const drag = useRef<Drag | null>(null)
  const lastSent = useRef("")
  const clicks = useRef({ time: 0, x: 0, y: 0, count: 0 })

  // The pixels come from Swift. The page may have missed some before it started, so it asks for the whole image.
  useEffect(() => {
    const stop = DocumentWindow.listen("frame", frame => applyFrame(canvas.current!, frame))
    void DocumentWindow.ready.then(() => DocumentWindow.requestFrame())
    return stop
  }, [])

  // The keyboard goes to a hidden field while text is being typed. It's a field, not key events, so that the system
  // can compose accents and input methods, which only it knows how to do.
  useEffect(() => {
    if (caret) typing.current?.focus()
  }, [caret])

  // Command-scroll or a pinch on the trackpad zooms. A listener of our own, because React's can't prevent the default.
  useEffect(() => {
    const element = viewport.current!
    let accumulated = 0
    const onWheel = (event: WheelEvent) => {
      if (!event.ctrlKey && !event.metaKey) return
      event.preventDefault()
      accumulated += event.deltaY
      if (Math.abs(accumulated) >= 30) {
        onZoomStep(accumulated < 0 ? 1 : -1)
        accumulated = 0
      }
    }
    element.addEventListener("wheel", onWheel, { passive: false })
    return () => element.removeEventListener("wheel", onWheel)
  }, [onZoomStep])

  const pixelAt = (event: PointerEvent): Pixel => {
    const box = canvas.current!.getBoundingClientRect()
    return { x: Math.floor((event.clientX - box.left) / zoom), y: Math.floor((event.clientY - box.top) / zoom) }
  }

  const modifiers = (event: PointerEvent) => ({ shift: event.shiftKey, alt: event.altKey })

  /** Counts clicks that follow each other closely, which pointer events don't. */
  const countClick = (event: PointerEvent): number => {
    const previous = clicks.current
    const again = event.timeStamp - previous.time < 400 && Math.hypot(event.clientX - previous.x, event.clientY - previous.y) < 5
    clicks.current = { time: event.timeStamp, x: event.clientX, y: event.clientY, count: again ? previous.count + 1 : 1 }
    return clicks.current.count
  }

  const placeIndicator = (pixel: Pixel | null) => {
    const element = indicator.current
    if (!element) return
    if (!pixel || footprint === 0) {
      element.style.display = "none"
      return
    }
    element.style.display = "block"
    element.style.width = element.style.height = `${footprint * zoom}px`
    element.style.left = `${(pixel.x - Math.floor(footprint / 2)) * zoom}px`
    element.style.top = `${(pixel.y - Math.floor(footprint / 2)) * zoom}px`
  }

  const onPointerDown = (event: PointerEvent<HTMLDivElement>) => {
    // The left button paints with the primary colour and the right one, or Control with the left, with the secondary.
    if (event.button !== 0 && event.button !== 2) return
    event.currentTarget.setPointerCapture(event.pointerId)
    if (tool === "hand") {
      const view = viewport.current!
      drag.current = { kind: "pan", x: event.clientX, y: event.clientY, left: view.scrollLeft, top: view.scrollTop }
      return
    }
    drag.current = { kind: "paint" }
    // The press takes the focus away from the field. It gets it back once the press is over.
    if (tool === "text") setTimeout(() => typing.current?.focus(), 0)
    const pixel = pixelAt(event)
    lastSent.current = `${pixel.x},${pixel.y},${event.shiftKey},${event.altKey}`
    void DocumentWindow.pointerDown({
      ...pixel,
      ...modifiers(event),
      clickCount: countClick(event),
      secondary: event.button === 2 || event.ctrlKey,
    })
  }

  const onPointerMove = (event: PointerEvent<HTMLDivElement>) => {
    const pixel = pixelAt(event)
    const inside = pixel.x >= 0 && pixel.y >= 0 && pixel.x < width && pixel.y < height
    onHover(inside ? pixel : null)
    placeIndicator(inside ? pixel : null)
    const over =
      !!selection &&
      pixel.x >= selection.x && pixel.y >= selection.y &&
      pixel.x < selection.x + selection.width && pixel.y < selection.y + selection.height
    event.currentTarget.dataset.over = over && (tool === "select" || tool === "lasso") ? "selection" : ""

    const current = drag.current
    if (current?.kind === "pan") {
      const view = viewport.current!
      view.scrollLeft = current.left - (event.clientX - current.x)
      view.scrollTop = current.top - (event.clientY - current.y)
      return
    }
    const key = `${pixel.x},${pixel.y},${event.shiftKey},${event.altKey}`
    if (key === lastSent.current && current) return
    if (current) {
      lastSent.current = key
      void DocumentWindow.pointerMove({ ...pixel, ...modifiers(event) })
    } else if (tool === "polygon" || tool === "filledPolygon") {
      // A polygon follows the pointer between clicks, to show the next side.
      void DocumentWindow.pointerHover({ ...pixel, ...modifiers(event) })
    }
  }

  const onPointerUp = (event: PointerEvent<HTMLDivElement>) => {
    const current = drag.current
    drag.current = null
    if (current?.kind === "paint") void DocumentWindow.pointerUp({ ...pixelAt(event), ...modifiers(event) })
  }

  const onPointerLeave = () => {
    if (drag.current) return
    onHover(null)
    placeIndicator(null)
  }

  const sendTyped = (field: HTMLTextAreaElement) => {
    if (field.value) void DocumentWindow.typeText(field.value)
    field.value = ""
  }

  const shape = tool === "eraser" ? "square" : "round"
  const points = outline.length > 0 ? pointsOf(outline, zoom) : null

  return (
    <div className="viewport" ref={viewport}>
      <div
        className={`stage tool-${tool}`}
        style={{ width: width * zoom, height: height * zoom }}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={onPointerUp}
        onPointerCancel={onPointerUp}
        onPointerLeave={onPointerLeave}
        onContextMenu={event => event.preventDefault()}
      >
        <canvas ref={canvas} />
        {zoom >= 8 && (
          <div
            className="grid"
            style={{ backgroundSize: `${zoom}px ${zoom}px` }}
          />
        )}
        {selection && (
          <svg
            className="selection"
            style={{ left: selection.x * zoom, top: selection.y * zoom, width: selection.width * zoom, height: selection.height * zoom }}
          >
            {points ? (
              <>
                <polygon className="under" points={points} />
                <polygon className="ants" points={points} />
              </>
            ) : (
              <>
                <rect className="under" x=".5" y=".5" width={selection.width * zoom - 1} height={selection.height * zoom - 1} />
                <rect className="ants" x=".5" y=".5" width={selection.width * zoom - 1} height={selection.height * zoom - 1} />
              </>
            )}
          </svg>
        )}
        {caret && (
          <div
            className="caret"
            style={{ left: caret.x * zoom, top: caret.y * zoom, width: caret.width * zoom, height: caret.height * zoom }}
          />
        )}
        <div ref={indicator} className={`indicator ${shape}`} />
      </div>
      {tool === "text" && (
        <textarea
          ref={typing}
          className="typing"
          aria-label="Text"
          autoCapitalize="off"
          autoCorrect="off"
          spellCheck={false}
          onInput={event => {
            if (!(event.nativeEvent as InputEvent).isComposing) sendTyped(event.currentTarget)
          }}
          onCompositionEnd={event => sendTyped(event.currentTarget)}
          onKeyDown={event => {
            // Shortcuts with ⌘ or Ctrl go on to the window; every other key is the text's.
            if (event.metaKey || event.ctrlKey) return
            event.stopPropagation()
            if (event.key === "Enter") {
              event.preventDefault()
              void DocumentWindow.typeText("\n")
            } else if (event.key === "Backspace") {
              event.preventDefault()
              void DocumentWindow.deleteBackward()
            } else if (event.key === "Escape") {
              event.preventDefault()
              void DocumentWindow.cancel()
            }
          }}
        />
      )}
    </div>
  )
})

/** The points of a lasso's outline as an SVG attribute, in screen pixels. */
function pointsOf(outline: readonly number[], zoom: number): string {
  const points: string[] = []
  for (let i = 0; i + 1 < outline.length; i += 2) {
    points.push(`${(outline[i]! + 0.5) * zoom},${(outline[i + 1]! + 0.5) * zoom}`)
  }
  return points.join(" ")
}
