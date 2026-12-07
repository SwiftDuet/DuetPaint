import { StrokeWindow } from "../bridge/StrokeWindow"
import { useTell } from "../useTell"

export function StrokeApp() {
  const widths = useTell(StrokeWindow, "widths") ?? []
  const current = useTell(StrokeWindow, "width")
  return (
    <div className="widths">
      {widths.map(width => (
        <button
          key={width}
          title={`${width} px`}
          aria-label={`${width} pixels`}
          className={width === current ? "selected" : undefined}
          onClick={() => void StrokeWindow.selectWidth(width)}
        >
          <span style={{ height: width }} />
        </button>
      ))}
    </div>
  )
}
