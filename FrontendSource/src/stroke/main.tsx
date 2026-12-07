import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import "../styles.css"
import "./stroke.css"
import { StrokeApp } from "./StrokeApp"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <StrokeApp />
  </StrictMode>,
)
