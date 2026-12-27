import { useEffect, useState } from 'react'
import { GlassButton } from '@/components/liquid-glass'

const RELEASE_URL = 'https://github.com/getsentrix/LSpoof-Plus/releases/latest'

const STEPS = [
  {
    kicker: 'STEP 01 / 04',
    title: 'Open the menu',
    body: 'After adding LocationSpoofer.dylib to a decrypted app, tap the floating status button or hold three fingers anywhere on the screen for 0.8 seconds. The sheet opens over the app you picked.',
    image: './shots/10-location-dark.png',
    caption: 'LSpoof+ inside Life360',
  },
  {
    kicker: 'STEP 02 / 04',
    title: 'Turn Spoofing on and pick a spot',
    body: 'Flip the main Spoofing switch, tap or drag the map, or search for a place. Set a GPS drift radius and pattern if you want small natural movement, then tap Save Settings.',
    image: './shots/01-location-light-drift.png',
    caption: 'Location tab with GPS drift circle',
  },
  {
    kicker: 'STEP 03 / 04',
    title: 'Walk or drive a route',
    body: 'In the Route tab, set a Start, add up to 10 stops, and set a Destination. Tap Get Route Directions, then Start Route. You can Pause, Slower, Faster, or Hold Here while it runs.',
    image: './shots/02-route-simulating.png',
    caption: 'Route simulation in progress',
  },
  {
    kicker: 'STEP 04 / 04',
    title: 'Move by hand, draw, or save',
    body: 'Use Move by Hand / Joystick with Walk, Jog, Run, Bike, or Drive presets. Draw Direct Path if you want a custom leg. Save bookmarks, export GPX / TCX / FIT, and back everything up in Saved.',
    image: './shots/09-joystick.png',
    caption: 'Joystick over Life360',
  },
]

type WalkthroughProps = {
  open: boolean
  onClose: () => void
}

export function Walkthrough({ open, onClose }: WalkthroughProps) {
  const [step, setStep] = useState(0)

  useEffect(() => {
    if (!open) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
      if (e.key === 'ArrowRight') setStep((s) => Math.min(STEPS.length - 1, s + 1))
      if (e.key === 'ArrowLeft') setStep((s) => Math.max(0, s - 1))
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [open, onClose])

  if (!open) return null
  const current = STEPS[step]
  const last = step === STEPS.length - 1

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="LSpoof+ walkthrough"
      className="fixed inset-0 z-[60] flex items-center justify-center bg-[#0b1020]/55 p-4 backdrop-blur-md"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-3xl rounded-[26px] border border-white/70 bg-white/85 p-5 sm:p-7 shadow-[0_30px_90px_-20px_rgba(20,40,90,0.4)] backdrop-blur-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 mb-4">
          <div>
            <div className="font-mono text-[10px] uppercase tracking-wider text-[#0a84ff]">{current.kicker}</div>
            <h2 className="text-xl sm:text-2xl font-bold tracking-tight text-[#111827] mt-1">{current.title}</h2>
          </div>
          <button
            type="button"
            aria-label="Close walkthrough"
            onClick={onClose}
            className="w-10 h-10 rounded-full bg-black/5 hover:bg-black/10 text-[#374151] text-xl leading-none flex items-center justify-center cursor-pointer"
          >
            &times;
          </button>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-12 gap-5 items-center">
          <div className="sm:col-span-5 flex justify-center">
            <div className="overflow-hidden rounded-[22px] border-[4px] border-[#1b1b20] bg-[#0b0b0e] shadow-[0_16px_36px_-14px_rgba(20,40,90,0.45)] aspect-[1170/2532] h-[300px]">
              <img src={current.image} alt={current.caption} className="h-full w-full object-contain" />
            </div>
          </div>
          <div className="sm:col-span-7 space-y-4">
            <p className="text-sm text-[#4b5563] leading-relaxed">{current.body}</p>
            <p className="font-mono text-[11px] text-[#5b6478]">{current.caption}</p>
            <div className="flex items-center gap-2 pt-1">
              {STEPS.map((s, i) => (
                <button
                  key={s.title}
                  type="button"
                  aria-label={`Go to step ${i + 1}`}
                  onClick={() => setStep(i)}
                  className={`h-2 rounded-full transition-all cursor-pointer ${i === step ? 'w-6 bg-[#0a84ff]' : 'w-2 bg-[#cbd5e1] hover:bg-[#94a3b8]'}`}
                />
              ))}
            </div>
          </div>
        </div>

        <div className="flex flex-wrap items-center justify-between gap-3 mt-5 pt-4 border-t border-black/10">
          <GlassButton
            size="sm"
            className="!text-[#111827]"
            disabled={step === 0}
            onClick={() => setStep((s) => Math.max(0, s - 1))}
          >
            ← Back
          </GlassButton>
          <div className="flex items-center gap-2">
            {last ? (
              <>
                <a
                  href="#install"
                  onClick={onClose}
                  className="text-xs font-medium text-[#0a84ff] hover:underline px-3 min-h-[36px] inline-flex items-center"
                >
                  Install steps
                </a>
                <GlassButton
                  size="sm"
                  material="tinted"
                  className="bg-[#0a84ff] !text-white"
                  onClick={() => window.open(RELEASE_URL, '_blank', 'noopener,noreferrer')}
                >
                  Download .dylib ↓
                </GlassButton>
              </>
            ) : (
              <GlassButton
                size="sm"
                material="tinted"
                className="bg-[#0a84ff] !text-white"
                onClick={() => setStep((s) => Math.min(STEPS.length - 1, s + 1))}
              >
                Next step →
              </GlassButton>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}
