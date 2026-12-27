import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react'

const CARD_W = 220
const CARD_H = 440
const SHOW_DELAY = 70

type HoverZoomProps = {
  src: string
  alt?: string
  children: ReactNode
  className?: string
}

/**
 * Amazon-style hover preview: an enlarged, uncropped photo in a frame that
 * follows the cursor. Position is written straight to the DOM inside rAF so
 * moving the pointer never triggers a React render (no lag or stretching).
 */
export function HoverZoom({ src, alt = '', children, className = '' }: HoverZoomProps) {
  const [visible, setVisible] = useState(false)
  const cardRef = useRef<HTMLDivElement>(null)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const raf = useRef<number | null>(null)
  const lastEvent = useRef<{ x: number; y: number } | null>(null)
  const suppressedUntil = useRef(0)

  const place = () => {
    raf.current = null
    const card = cardRef.current
    const pos = lastEvent.current
    if (!card || !pos) return

    // Above the cursor; beside it if there is no room above. Never below over card text.
    let x = pos.x - CARD_W / 2
    let y = pos.y - CARD_H - 18
    if (y < 12) {
      y = Math.min(Math.max(12, pos.y - CARD_H / 2), Math.max(12, window.innerHeight - CARD_H - 12))
      x = pos.x + 22 + CARD_W < window.innerWidth ? pos.x + 22 : pos.x - 22 - CARD_W
    }
    x = Math.min(Math.max(12, x), Math.max(12, window.innerWidth - CARD_W - 12))
    card.style.transform = `translate3d(${x}px, ${y}px, 0)`
  }

  useEffect(() => {
    const onScroll = () => {
      suppressedUntil.current = performance.now() + 260
      if (timer.current) clearTimeout(timer.current)
      setVisible(false)
    }
    window.addEventListener('wheel', onScroll, { passive: true })
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      window.removeEventListener('wheel', onScroll)
      window.removeEventListener('scroll', onScroll)
      if (timer.current) clearTimeout(timer.current)
      if (raf.current !== null) cancelAnimationFrame(raf.current)
    }
  }, [])

  const onPointerMove = (e: PointerEvent<HTMLDivElement>) => {
    if (e.pointerType !== 'mouse' || performance.now() < suppressedUntil.current) return
    lastEvent.current = { x: e.clientX, y: e.clientY }
    if (raf.current === null) raf.current = requestAnimationFrame(place)
    if (!visible && !timer.current) {
      timer.current = setTimeout(() => {
        timer.current = null
        if (performance.now() >= suppressedUntil.current) {
          setVisible(true)
          raf.current = requestAnimationFrame(place)
        }
      }, SHOW_DELAY)
    }
  }

  const onPointerLeave = () => {
    if (timer.current) clearTimeout(timer.current)
    timer.current = null
    setVisible(false)
  }

  return (
    <div className={className} onPointerMove={onPointerMove} onPointerLeave={onPointerLeave}>
      {children}
      {visible && (
        <div
          ref={cardRef}
          aria-hidden="true"
          className="pointer-events-none fixed left-0 top-0 z-[70] overflow-hidden rounded-[16px] border border-white/85 bg-[#f3f5fa] shadow-[0_20px_55px_-12px_rgba(20,40,90,0.45),0_2px_10px_rgba(20,40,90,0.15)] will-change-transform"
          style={{ width: CARD_W, height: CARD_H }}
        >
          <img src={src} alt={alt} className="h-full w-full object-contain" draggable={false} />
        </div>
      )}
    </div>
  )
}
