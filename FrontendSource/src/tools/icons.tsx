import type { ReactNode } from "react"
import type { Tool } from "../bridge/ToolsWindow"

const freeform = "M6 15c-3-4 0-9 5-9s6 2 8 4-1 9-7 9c-3 0-4-1-6-4z"
const polygon = "M5 17l3-10 8-2 3 9-6 5z"

/** The shape each tool draws, in a 24 × 24 box. The filled tools use the same shape, filled. */
const shapes: Record<Tool, { filled?: boolean; shape: ReactNode }> = {
  lasso: { shape: <path d="M4 11c0-3.5 4-6 8.5-6S20 7 20 10s-4 5.5-8.5 5.5c-1.5 0-2.5-.3-3.5-.8L6 19" strokeDasharray="2 2" /> },
  select: { shape: <rect x="4" y="5" width="16" height="14" strokeDasharray="2.5 2.5" /> },
  hand: {
    shape: (
      <path d="M8 13V6.5a1.2 1.2 0 0 1 2.4 0V11M10.4 10V4.5a1.2 1.2 0 0 1 2.4 0V10M12.800 10V5.5a1.2 1.2 0 0 1 2.4 0V11M15.2 11V8.5a1.2 1.2 0 0 1 2.4 0V15c0 3.5-2.5 5.5-5.5 5.5-2.5 0-4-1-5.5-3.5L5 13.5c-.6-1.2.9-2 1.800-1L8 14" />
    ),
  },
  text: { shape: <path d="M6 19L12 5l6 14M8.5 14h7" /> },
  bucket: {
    shape: (
      <>
        <path d="M5 12l6-6 7 7-6 6z" />
        <path d="M8 9l7 7" />
        <path d="M19 15c1 1.5 1.5 2.5 1.5 3.5a1.5 1.5 0 0 1-3 0c0-1 .5-2 1.5-3.5z" fill="currentColor" />
      </>
    ),
  },
  spray: {
    shape: (
      <>
        <rect x="4" y="11" width="8" height="9" rx="1" />
        <path d="M6 11V8h4v3" />
        <circle cx="15" cy="7" r=".9" fill="currentColor" />
        <circle cx="18" cy="5" r=".9" fill="currentColor" />
        <circle cx="18" cy="9" r=".9" fill="currentColor" />
        <circle cx="20.5" cy="7" r=".9" fill="currentColor" />
      </>
    ),
  },
  brush: {
    shape: (
      <>
        <path d="M19 4l1.5 1.5-7.5 8.5-3-3z" />
        <path d="M10 11c-3 0-4 2-4 4s-1 3-2 4c3 1 8 1 8-4" />
      </>
    ),
  },
  pencil: {
    shape: (
      <>
        <path d="M5 19l1-4L17 4l3 3L9 18z" />
        <path d="M15 6l3 3" />
      </>
    ),
  },
  eraser: {
    shape: (
      <>
        <path d="M4 16l8-9 7 6-5 6H8z" />
        <path d="M9 11l7 6" />
      </>
    ),
  },
  line: { shape: <path d="M5 19L19 5" /> },
  rectangle: { shape: <rect x="4" y="6" width="16" height="12" /> },
  filledRectangle: { filled: true, shape: <rect x="4" y="6" width="16" height="12" /> },
  roundedRectangle: { shape: <rect x="4" y="6" width="16" height="12" rx="4" /> },
  filledRoundedRectangle: { filled: true, shape: <rect x="4" y="6" width="16" height="12" rx="4" /> },
  oval: { shape: <ellipse cx="12" cy="12" rx="8" ry="6" /> },
  filledOval: { filled: true, shape: <ellipse cx="12" cy="12" rx="8" ry="6" /> },
  freeform: { shape: <path d={freeform} /> },
  filledFreeform: { filled: true, shape: <path d={freeform} /> },
  polygon: { shape: <path d={polygon} /> },
  filledPolygon: { filled: true, shape: <path d={polygon} /> },
}

/** The icon of a tool: a drawing in the current text colour. */
export function ToolIcon({ tool }: { tool: Tool }) {
  const { filled, shape } = shapes[tool]
  return (
    <svg
      viewBox="0 0 24 24"
      fill={filled ? "currentColor" : "none"}
      stroke="currentColor"
      strokeWidth="1.5"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {shape}
    </svg>
  )
}
