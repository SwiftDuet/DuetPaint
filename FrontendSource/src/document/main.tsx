import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import "../styles.css"
import "./document.css"
import { DocumentApp } from "./DocumentApp"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <DocumentApp />
  </StrictMode>,
)
