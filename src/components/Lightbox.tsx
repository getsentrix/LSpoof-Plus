import { useEffect } from 'react'
import { GlassButton } from '@/components/liquid-glass'

type LightboxProps = {
  src: string | null
  title?: string
  description?: string
  onClose: () => void
}

export function Lightbox({ src, title, description, onClose }: LightboxProps) {
  useEffect(() => {
    if (!src) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [src, onClose])

  if (!src) return null

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={title || 'Screenshot preview'}
      className="fixed inset-0 z-[60] flex items-center justify-center bg-[#0b1020]/65 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div
        className="relative flex max-h-[94vh] flex-col items-center gap-3"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="overflow-hidden rounded-[26px] border-[5px] border-[#1b1b20] bg-[#0b0b0e] shadow-[0_30px_90px_-20px_rgba(0,0,0,0.7)]">
          <img
            src={src}
            alt={title || 'LSpoof+ screenshot'}
            className="max-h-[82vh] w-auto max-w-[88vw] object-contain"
          />
        </div>
        <div className="flex items-center gap-4 rounded-full bg-white/85 px-4 py-2 backdrop-blur-xl border border-white/70">
          <div className="text-left">
            <div className="text-xs font-semibold text-[#111827]">{title}</div>
            {description && <div className="text-[11px] text-[#5b6478]">{description}</div>}
          </div>
          <GlassButton size="sm" className="!text-[#111827]" onClick={onClose}>
            Close
          </GlassButton>
        </div>
      </div>
    </div>
  )
}
