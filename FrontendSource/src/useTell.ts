import { useEffect, useState } from "react"

/** What every generated window object offers for reading its state. */
interface Telling {
  readonly state: object
  listen(name: never, callback: never): () => void
}

/**
 * The value that Swift tells the page under `name`, kept up to date, or `undefined` until the first one arrives.
 *
 * ```ts
 * const tool = useTell(ToolsWindow, "tool")
 * ```
 */
export function useTell<Window extends Telling, Name extends keyof Window["state"]>(
  window: Window,
  name: Name,
): Window["state"][Name] | undefined {
  type Value = Window["state"][Name]
  const [value, setValue] = useState<{ current: Value }>()
  useEffect(() => {
    const listen = window.listen as unknown as (name: Name, callback: (value: Value) => void) => () => void
    return listen(name, current => setValue({ current }))
  }, [window, name])
  return value?.current
}
