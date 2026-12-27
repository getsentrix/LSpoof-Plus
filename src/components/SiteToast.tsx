import { useEffect, useState } from 'react'
import { GlassCard } from '@/components/liquid-glass'

const EVENT = 'lspoof-site-toast'

/** Small feedback toast built on GlassCard, without the beta toaster's SVG label slicing. */
export function showToast(message: string) {
  if (typeof window === 'undefined') return
  window.dispatchEvent(new CustomEvent<string>(EVENT, { detail: message }))
}

export function SiteToast() {
  const [message, setMessage] = useState<string | null>(null)
  const [visible, setVisible] = useState(false)

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | null = null
    const onToast = (e: Event) => {
      const text = (e as CustomEvent<string>).detail
      setMessage(text)
      setVisible(true)
      if (timer) clearTimeout(timer)
      timer = setTimeout(() => setVisible(false), 2200)
    }
    window.addEventListener(EVENT, onToast)
    return () => {
      window.removeEventListener(EVENT, onToast)
      if (timer) clearTimeout(timer)
    }
  }, [])

  if (!message) return null
  return (
    <div
      className={`fixed bottom-6 left-1/2 z-50 -translate-x-1/2 transition-all duration-200 ${
        visible ? 'opacity-100 translate-y-0' : 'opacity-0 translate-y-3 pointer-events-none'
      }`}
      role="status"
      aria-live="polite"
    >
      <GlassCard surface="frosted" className="rounded-xl px-4 py-2.5 text-xs font-medium text-[#111827] whitespace-nowrap">
        {message}
      </GlassCard>
    </div>
  )
}
