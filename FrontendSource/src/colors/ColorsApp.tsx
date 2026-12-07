import { ColorsWindow } from "../bridge/ColorsWindow"
import { useTell } from "../useTell"

export function ColorsApp() {
  const palette = useTell(ColorsWindow, "palette") ?? []
  const primary = useTell(ColorsWindow, "primary")
  const secondary = useTell(ColorsWindow, "secondary")
  return (
    <div className="colors">
      <div className="chosen" title="Primary colour, in front, and secondary colour">
        <span className="secondary" style={{ backgroundColor: secondary }} />
        <span className="primary" style={{ backgroundColor: primary }} />
      </div>
      <div className="palette">
        {palette.map(color => (
          <button
            key={color}
            title={`${color}\nClick: primary. Right-click or Option-click: secondary.`}
            aria-label={color}
            className={["swatch", color === primary && "current", color === secondary && "second"].filter(Boolean).join(" ")}
            style={{ backgroundColor: color }}
            onClick={event =>
              void (event.altKey ? ColorsWindow.selectSecondary(color) : ColorsWindow.selectPrimary(color))
            }
            onContextMenu={event => {
              event.preventDefault()
              void ColorsWindow.selectSecondary(color)
            }}
          />
        ))}
      </div>
    </div>
  )
}
