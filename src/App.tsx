import { useRef, useState, type ReactNode } from 'react'
import {
  GlassBadge,
  GlassButton,
  GlassCard,
  GlassSurfaceProvider,
} from '@/components/liquid-glass'
import { GlassTabs } from '@/components/liquid-glass/glass-tabs'
import {
  GlassAccordion,
  GlassAccordionContent,
  GlassAccordionItem,
  GlassAccordionList,
  GlassAccordionTrigger,
} from '@/components/liquid-glass/glass-accordion'
import { SiteToast } from '@/components/SiteToast'
import { PhoneMockup, type PhoneMockupHandle } from '@/components/PhoneMockup'

const RELEASE_URL = 'https://github.com/getsentrix/LSpoof-Plus/releases/latest'
const REPO_URL = 'https://github.com/getsentrix/LSpoof-Plus'
const VIRUSTOTAL_URL = 'https://www.virustotal.com/gui/file-analysis/Y2VkOWZkZWI5NTgzNWRhMTBlOWQ3MTM3YjEyOGY3NWM6MTc5ODMzMTY5Mg=='
const SHA256 = 'd506ee12b19a14c66b76b00b7eefe195dbdd355c464be4ac429622ae283dc61b'

type InstallMethod = 'live' | 'sideloadly' | 'troll'

type Feature = {
  title: string
  body: string
}

const FEATURES: Feature[] = [
  {
    title: '1. One switch controls everything',
    body: 'Turn Spoofing on in the Location tab to change your GPS, or turn it off to go right back to your real GPS without restarting the app. Routes, joystick, and schedules all follow this switch.',
  },
  {
    title: '2. Tap or drag anywhere on the map',
    body: 'Drop a pin anywhere in the world, drag it directly on the map, paste a map link or coordinates, or search for a place.',
  },
  {
    title: '3. Realistic GPS drift',
    body: 'Pick a radius from 5m to 150m and a pattern: still, natural drift, orbit, or patrol. Your location does not look frozen in one exact spot.',
  },
  {
    title: '4. Multi-stop routes, drawing, and real roads',
    body: 'Add up to 10 stops with waits and place types, follow Apple Maps directions, look up real speed limits and traffic lights, or paint your own path with road snapping.',
  },
  {
    title: '5. Save places, routes, and backups',
    body: 'Bookmark places with their own drift radius, reopen saved routes, import or export GPX / TCX / FIT, and back everything up to a file or clipboard.',
  },
]

const INSTALL_STEPS: Record<InstallMethod, { title: string; steps: ReactNode[] }> = {
  live: {
    title: 'LiveContainer (recommended)',
    steps: [
      <>Download <code className="font-mono text-[12px]">LocationSpoofer.dylib</code> from the <a href={RELEASE_URL} className="underline underline-offset-4 text-[#0066cc]">latest release</a>.</>,
      <>Open <strong>LiveContainer</strong> and go to the <strong>Tweaks</strong> page.</>,
      <>Create a new folder for the tweak and move <code className="font-mono text-[12px]">LocationSpoofer.dylib</code> into that folder.</>,
      <>Open the decrypted app&apos;s settings inside LiveContainer and set its tweak folder to the folder you just made.</>,
      <>Launch the app. The floating LSpoof+ button should appear on screen. If it does not, close the app completely and open it again.</>,
    ],
  },
  sideloadly: {
    title: 'Sideloadly',
    steps: [
      <>Download <code className="font-mono text-[12px]">LocationSpoofer.dylib</code> from <a href={RELEASE_URL} className="underline underline-offset-4 text-[#0066cc]">Releases</a>.</>,
      <>Drag your decrypted <code className="font-mono text-[12px]">.ipa</code> into Sideloadly.</>,
      <>Open <strong>Advanced Options</strong>, then under <strong>Inject Dylibs / Frameworks</strong> add <code className="font-mono text-[12px]">LocationSpoofer.dylib</code>.</>,
      <>Click <strong>Start</strong> and wait for the install to finish.</>,
      <>Open the sideloaded app and look for the floating LSpoof+ button.</>,
    ],
  },
  troll: {
    title: 'TrollStore / Azule',
    steps: [
      <>Put your decrypted <code className="font-mono text-[12px]">.ipa</code> and <code className="font-mono text-[12px]">LocationSpoofer.dylib</code> in the same folder.</>,
      <><code className="font-mono text-[12px]">azule -i App.ipa -o SpoofedApp.ipa -f LocationSpoofer.dylib</code></>,
      <>Install <code className="font-mono text-[12px]">SpoofedApp.ipa</code> with TrollStore.</>,
      <>Open the app and look for the floating LSpoof+ button.</>,
    ],
  },
}

const DOWNLOAD_ACTION = () => {
  window.open(RELEASE_URL, '_blank', 'noopener,noreferrer')
}

function Highlights() {
  const items = [
    {
      n: '01',
      title: 'Works on newer iPhones',
      body: 'Built with 16KB page alignment for iOS 14.0 and newer, inside LiveContainer, TrollStore, or Sideloadly.',
    },
    {
      n: '02',
      title: 'Only affects the app you pick',
      body: 'Runs inside the sideloaded app itself. Apple Maps, Find My, and system GPS stay completely normal.',
    },
    {
      n: '03',
      title: 'Floating button you can hide',
      body: 'Tap the status button to open the menu, drag or tuck it into an edge, or turn it off and hold three fingers for 0.8 seconds instead.',
    },
  ]
  return (
    <section className="grid grid-cols-1 md:grid-cols-3 gap-3">
      {items.map((item) => (
        <GlassCard key={item.n} surface="frosted" className="rounded-2xl p-5">
          <div className="font-mono text-[11px] text-[#5b6478] mb-2">{item.n}</div>
          <h3 className="text-sm font-semibold text-[#111827]">{item.title}</h3>
          <p className="text-xs text-[#4b5563] leading-relaxed mt-1.5">{item.body}</p>
        </GlassCard>
      ))}
    </section>
  )
}

export default function App() {
  const phoneRef = useRef<PhoneMockupHandle>(null)
  const [activeFeature, setActiveFeature] = useState(0)
  const [installMethod, setInstallMethod] = useState<InstallMethod>('live')

  const selectFeature = (i: number) => {
    setActiveFeature(i)
    phoneRef.current?.triggerFeature(i)
  }

  return (
    <GlassSurfaceProvider surface="hybrid">
      <div className="min-h-screen flex flex-col">
        <div className="liquid-backdrop" aria-hidden="true">
          <div className="liquid-blob a" />
          <div className="liquid-blob b" />
          <div className="liquid-blob c" />
          <div className="liquid-blob d" />
        </div>

        <SiteToast />

        {/* Navigation */}
        <header className="sticky top-0 z-30 border-b border-white/50 bg-white/45 backdrop-blur-xl">
          <div className="max-w-5xl mx-auto px-5 h-14 flex items-center justify-between gap-3">
            <a href="#top" className="flex items-center gap-2.5">
              <img src="./assets/icon.png" alt="LSpoof+" className="w-7 h-7 rounded-lg" />
              <span className="font-semibold text-sm tracking-tight text-[#111827]">LSpoof+</span>
              <GlassBadge>v2.0.0</GlassBadge>
            </a>
            <div className="flex items-center gap-2 sm:gap-3">
              <a href="#demo" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Demo</a>
              <a href="#install" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Install</a>
              <a href={REPO_URL} target="_blank" rel="noreferrer" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Source</a>
              <GlassButton size="sm" material="tinted" className="bg-[#0a84ff] text-white" onClick={DOWNLOAD_ACTION}>
                Download .dylib
              </GlassButton>
            </div>
          </div>
        </header>

        <main id="top" className="flex-1 max-w-5xl w-full mx-auto px-5 space-y-20 py-14">
          {/* Hero */}
          <section className="space-y-6">
            <div className="font-mono text-[11px] uppercase tracking-wider text-[#5b6478]">
              iOS Tweak (.dylib) &bull; Free &amp; Open Source &bull; No Jailbreak
            </div>
            <h1 className="text-4xl sm:text-6xl font-bold tracking-[-0.04em] text-[#111827] leading-[1.08] max-w-2xl">
              Change your GPS location.<br />
              <span className="text-[#6b7280]">Inside any sideloaded iPhone app.</span>
            </h1>
            <p className="text-sm sm:text-base text-[#4b5563] max-w-xl leading-relaxed">
              Works with LiveContainer, TrollStore, and Sideloadly. Tap the floating button or hold three fingers on your screen to drop a pin, follow a multi-stop route, draw your own path, and add natural GPS movement—no computer needed.
            </p>
            <div className="flex flex-wrap items-center gap-3 pt-1">
              <GlassButton
                size="xl"
                material="tinted"
                className="bg-[#0a84ff] text-white"
                icon={<span aria-hidden="true">↓</span>}
                iconPosition="end"
                onClick={DOWNLOAD_ACTION}
              >
                Download LocationSpoofer.dylib
              </GlassButton>
              <GlassButton size="lg" className="!text-[#111827]" onClick={() => document.getElementById('install')?.scrollIntoView({ behavior: 'smooth' })}>
                How to Install
              </GlassButton>
              <GlassButton size="lg" className="!text-[#111827]" onClick={() => window.open(REPO_URL, '_blank', 'noopener,noreferrer')}>
                GitHub ↗
              </GlassButton>
            </div>
            <div className="flex flex-wrap items-center gap-3 text-[11px] font-mono text-[#5b6478]">
              <span>MIT License</span><span>&bull;</span>
              <a href={VIRUSTOTAL_URL} target="_blank" rel="noreferrer" className="underline underline-offset-4 hover:text-[#111827]">VirusTotal</a>
              <span>&bull;</span><span>iOS 14+</span>
              <span>&bull;</span><span>SHA256 {SHA256.slice(0, 12)}…</span>
            </div>
          </section>

          {/* Interactive Demo */}
          <section id="demo" className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-start">
            <div className="lg:col-span-5 lg:sticky lg:top-20">
              <PhoneMockup ref={phoneRef} />
            </div>
            <div className="lg:col-span-7 space-y-4">
              <div className="space-y-1.5">
                <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">Interactive Preview</div>
                <h2 className="text-2xl font-bold tracking-tight text-[#111827]">Feels like a built-in iOS menu.</h2>
                <p className="text-xs text-[#4b5563]">
                  Click any item below—or tap and drag inside the phone screen—to try the controls.
                </p>
              </div>
              <div className="space-y-2">
                {FEATURES.map((f, i) => (
                  <GlassCard
                    key={f.title}
                    material="clear"
                    surface={activeFeature === i ? 'liquid' : 'frosted'}
                    className={`rounded-xl transition-transform duration-200 ${activeFeature === i ? 'ring-1 ring-[#0a84ff]/40' : ''}`}
                  >
                    <button type="button" onClick={() => selectFeature(i)} className="w-full text-left p-4">
                      <div className="flex items-center justify-between gap-3 mb-1">
                        <h3 className="text-sm font-semibold text-[#111827]">{f.title}</h3>
                        <span className={`font-mono text-[10px] ${activeFeature === i ? 'text-[#0a84ff]' : 'text-[#8a93a5]'}`}>TRY IT</span>
                      </div>
                      <p className="text-xs text-[#4b5563] leading-relaxed">{f.body}</p>
                    </button>
                  </GlassCard>
                ))}
              </div>
            </div>
          </section>

          <Highlights />

          {/* Install */}
          <section id="install" className="space-y-5">
            <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-4">
              <div className="space-y-1">
                <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">Setup</div>
                <h2 className="text-xl font-semibold tracking-tight text-[#111827]">How to install</h2>
              </div>
              <GlassTabs<InstallMethod>
                aria-label="Install method"
                value={installMethod}
                onValueChange={setInstallMethod}
                size="sm"
                options={[
                  { value: 'live', label: 'LiveContainer' },
                  { value: 'sideloadly', label: 'Sideloadly' },
                  { value: 'troll', label: 'TrollStore' },
                ]}
              />
            </div>

            <GlassCard surface="frosted" className="rounded-2xl p-6">
              <h3 className="text-sm font-semibold text-[#111827] mb-3">{INSTALL_STEPS[installMethod].title}</h3>
              <ol className="space-y-2.5">
                {INSTALL_STEPS[installMethod].steps.map((step, i) => (
                  <li key={i} className="flex gap-3 text-xs text-[#374151] leading-relaxed">
                    <span className="font-mono text-[11px] text-[#6b7280] pt-0.5">{String(i + 1).padStart(2, '0')}</span>
                    <span>{step}</span>
                  </li>
                ))}
              </ol>
            </GlassCard>

            <GlassAccordion tempo="quick" className="max-w-2xl">
              <GlassAccordionList>
                <GlassAccordionItem value="checks">
                  <GlassAccordionTrigger>Install checks if the menu will not open</GlassAccordionTrigger>
                  <GlassAccordionContent>
                    <ul className="list-disc pl-5 space-y-1.5 text-xs text-[#374151]">
                      <li>Make sure the app is decrypted. A dylib cannot be injected into an App Store app directly.</li>
                      <li>Check that the tweak folder in LiveContainer points to the folder holding the .dylib.</li>
                      <li>Force close the host app and launch it again.</li>
                      <li>If the button is hidden, turn Floating Button back on in Location, or use the 3-finger hold.</li>
                      <li>Verify the SHA256 in SHA256SUMS: <span className="font-mono text-[10px] break-all">{SHA256}</span></li>
                    </ul>
                  </GlassAccordionContent>
                </GlassAccordionItem>
              </GlassAccordionList>
            </GlassAccordion>
          </section>

          {/* FAQ */}
          <section className="space-y-4">
            <h2 className="text-xl font-semibold tracking-tight text-[#111827]">Questions</h2>
            <GlassAccordion tempo="quick" className="max-w-3xl">
              <GlassAccordionList>
                <GlassAccordionItem value="jb">
                  <GlassAccordionTrigger>Do I need a jailbreak or a computer plugged in?</GlassAccordionTrigger>
                  <GlassAccordionContent>
                    No. Once the file is added to your app using LiveContainer, TrollStore, or Sideloadly, everything runs right on your iPhone. You never need to plug into a PC or Mac.
                  </GlassAccordionContent>
                </GlassAccordionItem>
                <GlassAccordionItem value="system">
                  <GlassAccordionTrigger>Does this change my location for my whole iPhone?</GlassAccordionTrigger>
                  <GlassAccordionContent>
                    No. Because iOS keeps apps separate, LSpoof+ only changes the location for the specific app you add it to. Your real Apple Maps, Find My, and system GPS stay normal.
                  </GlassAccordionContent>
                </GlassAccordionItem>
                <GlassAccordionItem value="hide">
                  <GlassAccordionTrigger>How do I hide or reopen the menu?</GlassAccordionTrigger>
                  <GlassAccordionContent>
                    Tap the × button in the top-right corner or pull the sheet down to hide it. Hold three fingers anywhere for 0.8 seconds to bring it back. You can also turn off the floating button under Location → Preferences.
                  </GlassAccordionContent>
                </GlassAccordionItem>
                <GlassAccordionItem value="version">
                  <GlassAccordionTrigger>What changed from v1.2.10 to v2.0.0?</GlassAccordionTrigger>
                  <GlassAccordionContent>
                    The full v2 rewrite: a three-tab menu, floating status button, master Spoofing switch, multi-stop routes with real roads and freehand drawing, joystick speed presets, GPX / TCX / FIT import and export, safe zone auto-return, backup and restore, crash guards, and a native iOS look. The full list is in <a href={`${REPO_URL}/blob/main/CHANGELOG.md`} className="underline">CHANGELOG.md</a>.
                  </GlassAccordionContent>
                </GlassAccordionItem>
              </GlassAccordionList>
            </GlassAccordion>
          </section>
        </main>

        {/* Footer */}
        <footer className="border-t border-white/50 bg-white/35 backdrop-blur-xl py-7">
          <div className="max-w-5xl mx-auto px-5 flex flex-col sm:flex-row items-center justify-between gap-4 text-xs text-[#5b6478]">
            <div>MIT License &bull; Maintained by <a href="https://github.com/getsentrix" target="_blank" rel="noreferrer" className="text-[#111827] hover:underline">@getsentrix</a></div>
            <div className="flex items-center gap-5 font-mono text-[11px]">
              <a href={REPO_URL} target="_blank" rel="noreferrer" className="hover:text-[#111827]">GitHub</a>
              <a href={RELEASE_URL} target="_blank" rel="noreferrer" className="hover:text-[#111827]">Releases</a>
              <a href={VIRUSTOTAL_URL} target="_blank" rel="noreferrer" className="hover:text-[#111827]">VirusTotal</a>
            </div>
          </div>
        </footer>
      </div>
    </GlassSurfaceProvider>
  )
}
