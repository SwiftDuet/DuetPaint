import { ToolsWindow, type Tool } from "../bridge/ToolsWindow"
import { useTell } from "../useTell"
import { ToolIcon } from "./icons"

/** The tools in the order of the palette, two to a row, with the name that shows in the tooltip. */
const tools: readonly (readonly [Tool, string])[] = [
  ["lasso", "Lasso"],
  ["select", "Select"],
  ["hand", "Hand (scrolls the image)"],
  ["text", "Text (click, then type)"],
  ["bucket", "Paint bucket"],
  ["spray", "Spray can"],
  ["brush", "Brush"],
  ["pencil", "Pencil"],
  ["eraser", "Eraser"],
  ["line", "Line (Shift: 45°)"],
  ["freeform", "Freeform outline"],
  ["rectangle", "Rectangle (Shift: square)"],
  ["filledRectangle", "Filled rectangle (Shift: square)"],
  ["roundedRectangle", "Rounded rectangle (Shift: square)"],
  ["filledRoundedRectangle", "Filled rounded rectangle (Shift: square)"],
  ["oval", "Oval (Shift: circle)"],
  ["filledOval", "Filled oval (Shift: circle)"],
  ["filledFreeform", "Filled freeform shape"],
  ["polygon", "Polygon (double-click to close)"],
  ["filledPolygon", "Filled polygon (double-click to close)"],
]

export function ToolsApp() {
  const current = useTell(ToolsWindow, "tool")
  return (
    <div className="tools">
      {tools.map(([tool, name]) => (
        <button
          key={tool}
          title={name}
          aria-label={name}
          className={tool === current ? "selected" : undefined}
          onClick={() => void ToolsWindow.selectTool(tool)}
        >
          <ToolIcon tool={tool} />
        </button>
      ))}
    </div>
  )
}
