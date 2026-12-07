import { useState, type FormEvent, type ReactNode } from "react"

/** The largest side that Swift accepts. */
const maximumSide = 2048

function Modal({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="backdrop">
      <div className="dialog" role="dialog" aria-label={title}>
        <h1>{title}</h1>
        {children}
      </div>
    </div>
  )
}

/** Asks for the size of a new image. */
export function NewDialog(props: {
  width: number
  height: number
  onCreate: (width: number, height: number) => void
  onCancel: () => void
}) {
  const [width, setWidth] = useState(String(props.width))
  const [height, setHeight] = useState(String(props.height))
  const valid = (text: string) => /^\d+$/.test(text) && Number(text) >= 1 && Number(text) <= maximumSide

  const submit = (event: FormEvent) => {
    event.preventDefault()
    if (valid(width) && valid(height)) props.onCreate(Number(width), Number(height))
  }

  return (
    <Modal title="New image">
      <form onSubmit={submit}>
        <label>
          Width
          <input inputMode="numeric" autoFocus value={width} onChange={event => setWidth(event.target.value)} aria-invalid={!valid(width)} />
        </label>
        <label>
          Height
          <input inputMode="numeric" value={height} onChange={event => setHeight(event.target.value)} aria-invalid={!valid(height)} />
        </label>
        <p className="hint">From 1 to {maximumSide} pixels.</p>
        <div className="buttons">
          <button type="button" onClick={props.onCancel}>Cancel</button>
          <button type="submit" className="selected" disabled={!valid(width) || !valid(height)}>Create</button>
        </div>
      </form>
    </Modal>
  )
}

/** Asks whether the user wants to lose the unsaved changes to do something else. */
export function ConfirmDialog(props: { action: string; onAnswer: (discard: boolean) => void }) {
  return (
    <Modal title="Unsaved changes">
      <p>The image has changes that are not saved. Discard them and {props.action}?</p>
      <div className="buttons">
        <button autoFocus onClick={() => props.onAnswer(false)}>Cancel</button>
        <button onClick={() => props.onAnswer(true)}>Discard changes</button>
      </div>
    </Modal>
  )
}
