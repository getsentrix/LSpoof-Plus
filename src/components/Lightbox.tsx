import { useEffect } from 'react'
import { GlassButton } from '@/components/liquid-glass'

export type GalleryItem = {
  image: string
  title: string
  description: string
}

type LightboxProps = {
  items: GalleryItem[]
  index: number | null
  onIndexChange: (index: number) => void
  onClose: () => void
}

export function Lightbox({ items, index, onIndexChange, onClose }: LightboxProps) {
  useEffect(() => {
    if (index === null) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
      if (e.key === 'ArrowRight') onIndexChange((index + 1) % items.length)
      if (e.key === 'ArrowLeft') onIndexChange((index - 1 + items.length) % items.length)
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [index, items.length, onIndexChange, onClose])

  if (index === null || !items[index]) return null
  const current = items[index]
  const prev = () => onIndexChange((index - 1 + items.length) % items.length)
  const next = () => onIndexChange((index + 1) % items.length)

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={current.title}
      className="fixed inset-0 z-[60] flex items-center justify-center bg-[#0b1020]/65 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div
        className="relative flex max-h-[94vh] w-full max-w-5xl flex-col items-center gap-3"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex w-full items-center justify-between gap-3">
          <div className="rounded-full bg-white/85 px-4 py-1.5 text-xs font-semibold text-[#111827] backdrop-blur-xl">
            {current.title}
            <span className="ml-2 font-mono text-[10px] text-[#5b6478]">
              {String(index + 1).padStart(2, '0')} / {String(items.length).padStart(2, '0')}
            </span>
          </div>
          <GlassButton size="sm" className="!text-[#111827]" onClick={onClose}>
            Close
          </GlassButton>
        </div>

        <div className="flex w-full items-center justify-center gap-3 sm:gap-5">
          <button
            type="button"
            aria-label="Previous screenshot"
            onClick={prev}
            className="w-11 h-11 shrink-0 rounded-full bg-white/85 border border-white/70 text-[#111827] text-lg flex items-center justify-center shadow-lg hover:bg-white cursor-pointer transition-transform active:scale-95"
          >
            ←
          </button>
          <div className="overflow-hidden rounded-[26px] border-[5px] border-[#1b1b20] bg-[#0b0b0e] shadow-[0_30px_90px_-20px_rgba(0,0,0,0.7)]">
            <img
              src={current.image}
              alt={current.title}
              className="max-h-[76vh] w-auto max-w-[78vw] object-contain"
            />
          </div>
          <button
            type="button"
            aria-label="Next screenshot"
            onClick={next}
            className="w-11 h-11 shrink-0 rounded-full bg-white/85 border border-white/70 text-[#111827] text-lg flex items-center justify-center shadow-lg hover:bg-white cursor-pointer transition-transform active:scale-95"
          >
            →
          </button>
        </div>

        <div className="rounded-full bg-white/85 px-4 py-1.5 text-[11px] text-[#5b6478] backdrop-blur-xl">
          {current.description} &bull; use ← / → keys
        </div>
      </div>
    </div>
  )
}
