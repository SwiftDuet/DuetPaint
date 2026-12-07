import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import "../styles.css"
import "./tools.css"
import { ToolsApp } from "./ToolsApp"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <ToolsApp />
  </StrictMode>,
)
