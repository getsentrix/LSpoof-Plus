import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react'

const PREVIEW_W = 240
const PREVIEW_H = 360
const ZOOM = 1.9
const SHOW_DELAY = 130

type HoverZoomProps = {
  src: string
  alt?: string
  children: ReactNode
  className?: string
}

/** Amazon-style hover lens: a zoomed frame above/beside the cursor, never trapping scroll. */
export function HoverZoom({ src, alt = '', children, className = '' }: HoverZoomProps) {
  const [lens, setLens] = useState<{
    left: number
    top: number
    bgX: number
    bgY: number
    bgW: number
    bgH: number
  } | null>(null)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const suppressedUntil = useRef(0)

  useEffect(() => {
    const onScroll = () => {
      suppressedUntil.current = performance.now() + 320
      if (timer.current) clearTimeout(timer.current)
      setLens(null)
    }
    window.addEventListener('wheel', onScroll, { passive: true })
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      window.removeEventListener('wheel', onScroll)
      window.removeEventListener('scroll', onScroll)
      if (timer.current) clearTimeout(timer.current)
    }
  }, [])

  const onPointerMove = (e: PointerEvent<HTMLDivElement>) => {
    if (e.pointerType !== 'mouse' || performance.now() < suppressedUntil.current) return
    const rect = e.currentTarget.getBoundingClientRect()
    if (rect.width <= 0 || rect.height <= 0) return

    const relX = Math.min(1, Math.max(0, (e.clientX - rect.left) / rect.width))
    const relY = Math.min(1, Math.max(0, (e.clientY - rect.top) / rect.height))
    const bgW = rect.width * ZOOM
    const bgH = rect.height * ZOOM
    const bgX = Math.min(0, Math.max(PREVIEW_W - bgW, PREVIEW_W / 2 - relX * bgW))
    const bgY = Math.min(0, Math.max(PREVIEW_H - bgH, PREVIEW_H / 2 - relY * bgH))

    const aboveTop = e.clientY - PREVIEW_H - 18
    const left = Math.min(
      Math.max(12, e.clientX - PREVIEW_W / 2),
      Math.max(12, window.innerWidth - PREVIEW_W - 12),
    )
    // Above the cursor first; if there is no room, sit beside it (never below over card text).
    let top = aboveTop
    let finalLeft = left
    if (aboveTop < 12) {
      top = Math.min(Math.max(12, e.clientY - PREVIEW_H / 2), Math.max(12, window.innerHeight - PREVIEW_H - 12))
      finalLeft = e.clientX + 22 + PREVIEW_W < window.innerWidth ? e.clientX + 22 : Math.max(12, e.clientX - 22 - PREVIEW_W)
    }

    const next = { left: finalLeft, top, bgX, bgY, bgW, bgH }
    if (timer.current) clearTimeout(timer.current)
    timer.current = setTimeout(() => {
      if (performance.now() >= suppressedUntil.current) setLens(next)
    }, SHOW_DELAY)
  }

  const onPointerLeave = () => {
    if (timer.current) clearTimeout(timer.current)
    setLens(null)
  }

  return (
    <div className={className} onPointerMove={onPointerMove} onPointerLeave={onPointerLeave}>
      {children}
      {lens && (
        <div
          aria-hidden="true"
          className="pointer-events-none fixed z-[70] overflow-hidden rounded-[14px] border border-white/80 bg-[#f2f2f7] shadow-[0_18px_50px_-12px_rgba(20,40,90,0.45),0_2px_10px_rgba(20,40,90,0.18)]"
          style={{ left: lens.left, top: lens.top, width: PREVIEW_W, height: PREVIEW_H }}
        >
          <div
            style={{
              width: '100%',
              height: '100%',
              backgroundImage: `url("${src}")`,
              backgroundRepeat: 'no-repeat',
              backgroundSize: `${lens.bgW}px ${lens.bgH}px`,
              backgroundPosition: `${lens.bgX}px ${lens.bgY}px`,
            }}
          />
        </div>
      )}
    </div>
  )
}
