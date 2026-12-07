import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import "../styles.css"
import "./colors.css"
import { ColorsApp } from "./ColorsApp"

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <ColorsApp />
  </StrictMode>,
)
