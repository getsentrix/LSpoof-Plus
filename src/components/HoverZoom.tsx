import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react'

const LENS_W = 260
const LENS_H = 370
const ZOOM = 2.4
const NAT_W = 1170
const NAT_H = 2532
const SHOW_DELAY = 60

type HoverZoomProps = {
  src: string
  alt?: string
  children: ReactNode
  className?: string
}

/**
 * Amazon-style magnifier: enlarges the exact area under the cursor.
 * Position and zoomed-image offset are written straight to the DOM in rAF,
 * so there is no React render per mouse move and the aspect ratio never stretches.
 */
export function HoverZoom({ src, alt = '', children, className = '' }: HoverZoomProps) {
  const [visible, setVisible] = useState(false)
  const lensRef = useRef<HTMLDivElement>(null)
  const imgRef = useRef<HTMLImageElement>(null)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const raf = useRef<number | null>(null)
  const pointer = useRef<{ x: number; y: number; rect: DOMRect } | null>(null)
  const suppressedUntil = useRef(0)

  const render = () => {
    raf.current = null
    const lens = lensRef.current
    const img = imgRef.current
    const p = pointer.current
    if (!lens || !img || !p) return

    const { x, y, rect } = p
    // Same cover math the thumbnail uses, so the magnified slice matches what's under the cursor.
    const coverScale = Math.max(rect.width / NAT_W, rect.height / NAT_H)
    const renderedW = NAT_W * coverScale
    const renderedH = NAT_H * coverScale
    const offsetX = (rect.width - renderedW) / 2
    const offsetY = (rect.height - renderedH) / 2

    const imgX = x - rect.left - offsetX
    const imgY = y - rect.top - offsetY
    const zoomW = renderedW * ZOOM
    const zoomH = renderedH * ZOOM

    let tx = LENS_W / 2 - imgX * ZOOM
    let ty = LENS_H / 2 - imgY * ZOOM
    tx = Math.min(0, Math.max(LENS_W - zoomW, tx))
    ty = Math.min(0, Math.max(LENS_H - zoomH, ty))

    img.style.width = `${zoomW}px`
    img.style.height = `${zoomH}px`
    img.style.transform = `translate3d(${tx}px, ${ty}px, 0)`

    // Place the lens above the cursor, or beside it if there is no room above.
    let lensX = x - LENS_W / 2
    let lensY = y - LENS_H - 18
    if (lensY < 12) {
      lensY = Math.min(Math.max(12, y - LENS_H / 2), Math.max(12, window.innerHeight - LENS_H - 12))
      lensX = x + 22 + LENS_W < window.innerWidth ? x + 22 : x - 22 - LENS_W
    }
    lensX = Math.min(Math.max(12, lensX), Math.max(12, window.innerWidth - LENS_W - 12))
    lens.style.transform = `translate3d(${lensX}px, ${lensY}px, 0)`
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
    pointer.current = { x: e.clientX, y: e.clientY, rect: e.currentTarget.getBoundingClientRect() }
    if (raf.current === null) raf.current = requestAnimationFrame(render)
    if (!visible && !timer.current) {
      timer.current = setTimeout(() => {
        timer.current = null
        if (performance.now() >= suppressedUntil.current) {
          setVisible(true)
          raf.current = requestAnimationFrame(render)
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
          ref={lensRef}
          aria-hidden="true"
          className="pointer-events-none fixed left-0 top-0 z-[70] overflow-hidden rounded-[16px] border border-white/85 bg-[#0b0b0e] shadow-[0_20px_55px_-12px_rgba(20,40,90,0.5),0_2px_10px_rgba(20,40,90,0.2)] will-change-transform"
          style={{ width: LENS_W, height: LENS_H }}
        >
          <img
            ref={imgRef}
            src={src}
            alt={alt}
            draggable={false}
            className="block max-w-none origin-top-left will-change-transform"
          />
        </div>
      )}
    </div>
  )
}
