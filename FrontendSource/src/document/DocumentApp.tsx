import { useCallback, useEffect, useState } from "react"
import { DocumentWindow, type ImageSize } from "../bridge/DocumentWindow"
import { useTell } from "../useTell"
import { CanvasView, type Pixel } from "./CanvasView"
import { ConfirmDialog, NewDialog } from "./Dialogs"

/** The zoom levels, as a factor of the image's size. */
const zooms = [0.25, 0.5, 1, 2, 3, 4, 6, 8, 12, 16]

export function DocumentApp() {
  const tool = useTell(DocumentWindow, "tool")
  const footprint = useTell(DocumentWindow, "footprint")
  const document = useTell(DocumentWindow, "document")
  const selection = useTell(DocumentWindow, "selection")
  const outline = useTell(DocumentWindow, "selectionOutline")
  const caret = useTell(DocumentWindow, "caret")

  const [zoom, setZoom] = useState(1)
  const [hover, setHover] = useState<Pixel | null>(null)
  const [asking, setAsking] = useState<{ resolve: (size: ImageSize | null) => void } | null>(null)
  const [confirm, setConfirm] = useState<{ action: string; resolve: (discard: boolean) => void } | null>(null)
  const [notice, setNotice] = useState<{ text: string; id: number } | null>(null)

  const stepZoom = useCallback((direction: 1 | -1) => {
    setZoom(current => {
      const index = zooms.indexOf(current)
      return zooms[Math.min(Math.max(index + direction, 0), zooms.length - 1)]!
    })
  }, [])

  // Swift asks before it throws away unsaved changes, because only the page can show the question.
  useEffect(
    () => DocumentWindow.answer("confirmDiscard", action => new Promise<boolean>(resolve => setConfirm({ action, resolve }))),
    [],
  )

  // Swift asks for the size of a new image, from the File menu or the New button, because only the page has the dialog.
  useEffect(
    () => DocumentWindow.answer("askImageSize", () => new Promise<ImageSize | null>(resolve => setAsking({ resolve }))),
    [],
  )

  // Swift tells the reason that something failed. The same text twice is two notices, hence the counter.
  useEffect(() => {
    let id = 0
    return DocumentWindow.listen("notice", text => {
      if (text) setNotice({ text, id: ++id })
    })
  }, [])
  useEffect(() => {
    if (!notice) return
    const timer = setTimeout(() => setNotice(null), 6000)
    return () => clearTimeout(timer)
  }, [notice])

  // Keys. The menu bar has the shortcuts with ⌘ or Ctrl, and the commands of the files and of the history; the page
  // keeps the keys of its dialogs, of the selection and of the zoom.
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.target instanceof HTMLInputElement) return
      const command = event.metaKey || event.ctrlKey
      const key = event.key.toLowerCase()
      const handled = (action: () => void) => {
        event.preventDefault()
        action()
      }
      if (confirm || asking) {
        if (key === "escape") {
          handled(() => {
            if (confirm) {
              confirm.resolve(false)
              setConfirm(null)
            } else {
              asking?.resolve(null)
              setAsking(null)
            }
          })
        }
        return
      }
      if (command) return
      else if (key === "escape") handled(() => void DocumentWindow.cancel())
      else if (key === "delete" || key === "backspace") handled(() => void DocumentWindow.clearSelection())
      else if (key === "+" || key === "=") handled(() => stepZoom(1))
      else if (key === "-") handled(() => stepZoom(-1))
    }
    window.addEventListener("keydown", onKeyDown)
    return () => window.removeEventListener("keydown", onKeyDown)
  }, [confirm, asking, stepZoom])

  if (!document || !tool) return null

  return (
    <div className="app">
      <CanvasView
        tool={tool}
        footprint={footprint ?? 0}
        width={document.width}
        height={document.height}
        zoom={zoom}
        selection={selection ?? null}
        outline={outline ?? []}
        caret={caret ?? null}
        onHover={setHover}
        onZoomStep={stepZoom}
      />

      <div className="status">
        <span>{hover ? `${hover.x}, ${hover.y}` : "—"}</span>
        <span>{document.width} × {document.height}</span>
        <span>{selection ? `Selection ${selection.width} × ${selection.height}` : ""}</span>
        <div className="zoom">
          <button onClick={() => stepZoom(-1)} disabled={zoom === zooms[0]} title="Zoom out (−)" aria-label="Zoom out">−</button>
          <button className="level" onClick={() => setZoom(1)} title="Actual size">{Math.round(zoom * 100)}%</button>
          <button onClick={() => stepZoom(1)} disabled={zoom === zooms[zooms.length - 1]} title="Zoom in (+)" aria-label="Zoom in">+</button>
        </div>
      </div>

      {notice && (
        <div className="notice" role="alert" onClick={() => setNotice(null)}>{notice.text}</div>
      )}
      {asking && (
        <NewDialog
          width={document.width}
          height={document.height}
          onCreate={(width, height) => {
            asking.resolve({ width, height })
            setAsking(null)
          }}
          onCancel={() => {
            asking.resolve(null)
            setAsking(null)
          }}
        />
      )}
      {confirm && (
        <ConfirmDialog
          action={confirm.action}
          onAnswer={discard => {
            confirm.resolve(discard)
            setConfirm(null)
          }}
        />
      )}
    </div>
  )
}
