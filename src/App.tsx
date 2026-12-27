import { useState, type CSSProperties, type ReactNode } from 'react'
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
import { SiteToast, showToast } from '@/components/SiteToast'

import DotGrid from '@/components/DotGrid'
import MagicBento, { type MagicBentoItem } from '@/components/MagicBento'
import GlareHover from '@/components/GlareHover'
import FadeContent from '@/components/FadeContent'
import { HoverZoom } from '@/components/HoverZoom'
import { Lightbox } from '@/components/Lightbox'
import { Walkthrough } from '@/components/Walkthrough'
import { TextEffect } from '@/components/motion-primitives/text-effect'
import {
  ImageComparison,
  ImageComparisonImage,
  ImageComparisonSlider,
} from '@/components/motion-primitives/image-comparison'
import { TransitionPanel } from '@/components/motion-primitives/transition-panel'
import { Marquee } from '@/components/ui/marquee'
import { SparklesCore } from '@/components/ui/sparkles'
import { IPhone17ProMax } from '@/components/ui/apple-iphone-17-pro'

const RELEASE_URL = 'https://github.com/getsentrix/LSpoof-Plus/releases/latest'
const REPO_URL = 'https://github.com/getsentrix/LSpoof-Plus'
const VIRUSTOTAL_URL = 'https://www.virustotal.com/gui/file-analysis/Y2VkOWZkZWI5NTgzNWRhMTBlOWQ3MTM3YjEyOGY3NWM6MTc5ODMzMTY5Mg=='
const SHA256 = 'd506ee12b19a14c66b76b00b7eefe195dbdd355c464be4ac429622ae283dc61b'

const SHOTS = {
  drift: './shots/01-location-light-drift.png',
  simulating: './shots/02-route-simulating.png',
  routeIdle: './shots/03-route-idle.png',
  routeStart: './shots/04-route-start.png',
  playback: './shots/05-route-playback.png',
  draw: './shots/06-draw-path.png',
  savedTop: './shots/07-saved-top.png',
  savedBackup: './shots/08-saved-backup.png',
  joystick: './shots/09-joystick.png',
  dark: './shots/10-location-dark.png',
}

const CAPABILITIES = [
  'Drop a pin anywhere',
  'Natural GPS drift',
  'Up to 10 route stops',
  'Draw your own path',
  'Real roads and limits',
  'Move by hand joystick',
  'Safe zone auto-return',
  'Backup and restore',
]

const BENTO_SHOTS = [
  SHOTS.savedTop,
  SHOTS.routeStart,
  SHOTS.playback,
  SHOTS.draw,
  SHOTS.joystick,
  SHOTS.savedBackup,
]

function bentoCard(label: string, title: string, description: string, shot: string): MagicBentoItem {
  return {
    label,
    title,
    description,
    colSpan: 1,
    content: (
      <div className="flex h-full flex-col p-3">
        <div className="relative min-h-0 flex-1 flex justify-center rounded-[14px] border border-black/5 bg-[#eef1f7] overflow-hidden">
          <img
            src={shot}
            alt={title}
            className="h-full w-auto max-w-full object-contain"
            draggable={false}
          />
        </div>
        <div className="px-1 pt-3">
          <div className="font-mono text-[10px] uppercase tracking-wide text-[#0a84ff]">{label}</div>
          <h3 className="text-sm font-semibold text-[#111827] mt-1">{title}</h3>
          <p className="text-xs text-[#4b5563] mt-1 leading-relaxed">{description}</p>
        </div>
      </div>
    ),
  }
}

const BENTO_ITEMS: MagicBentoItem[] = [
  bentoCard('MENU', 'Everything in three tabs', 'Location, Route, and Saved. No nested settings dumps, no extra tab.', BENTO_SHOTS[0]),
  bentoCard('ROUTES', 'Multi-stop routes', 'Add up to 10 stops, each with its own path, wait, and place type.', BENTO_SHOTS[1]),
  bentoCard('PLAYBACK', 'Live route controls', 'Pause, Slower, Faster, and Hold Here while the route is running.', BENTO_SHOTS[2]),
  bentoCard('DRAW', 'Paint your own path', 'Draw a direct leg with one finger, pan with two, then Undo or Done.', BENTO_SHOTS[3]),
  bentoCard('JOYSTICK', 'Move by hand', 'Walk, Jog, Run, Bike, or Drive presets with a live speed HUD.', BENTO_SHOTS[4]),
  bentoCard('SAVED', 'Places and backups', 'Bookmarks, saved routes, recents, and JSON backup to file or clipboard.', BENTO_SHOTS[5]),
]

const GALLERY_ITEMS = [
  { image: SHOTS.dark, title: 'Location · Dark', description: 'Spoofing active inside Life360' },
  { image: SHOTS.drift, title: 'GPS Drift', description: 'Purple circle shows the drift radius' },
  { image: SHOTS.simulating, title: 'Route Simulating', description: 'Live vehicle marker on the route' },
  { image: SHOTS.playback, title: 'Playback Controls', description: 'Pause, Slower, Faster, Hold Here' },
  { image: SHOTS.draw, title: 'Draw Direct Path', description: 'Freehand stroke with Undo / Done' },
  { image: SHOTS.routeStart, title: 'Start Route', description: 'Per-leg directions before you start' },
  { image: SHOTS.joystick, title: 'Joystick', description: 'Move by hand with speed presets' },
  { image: SHOTS.savedTop, title: 'Saved Tab', description: 'Bookmarks with one-tap Select' },
  { image: SHOTS.savedBackup, title: 'Backup', description: 'Export or restore from clipboard' },
  { image: SHOTS.routeIdle, title: 'Route Waypoints', description: 'Start, stops, and destination' },
]

type InstallMethod = 'live' | 'sideloadly' | 'troll'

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

function CopyChecksum() {
  return (
    <button
      type="button"
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(SHA256)
          showToast('SHA256 copied.')
        } catch {
          showToast('SHA256: ' + SHA256.slice(0, 16) + '…')
        }
      }}
      className="font-mono text-[11px] text-[#5b6478] hover:text-[#111827] underline underline-offset-4 cursor-pointer"
      title="Copy full SHA256 checksum"
    >
      SHA256 {SHA256.slice(0, 12)}… ⧉
    </button>
  )
}

export default function App() {
  const [installMethod, setInstallMethod] = useState<InstallMethod>('live')
  const [walkthroughOpen, setWalkthroughOpen] = useState(false)
  const [lightbox, setLightbox] = useState<{
    src: string
    title: string
    description: string
  } | null>(null)
  const methodIndex: Record<InstallMethod, number> = { live: 0, sideloadly: 1, troll: 2 }

  return (
    <GlassSurfaceProvider surface="hybrid">
      <div className="relative min-h-screen flex flex-col overflow-x-clip">
        <div className="liquid-backdrop" aria-hidden="true">
          <div className="liquid-blob a" />
          <div className="liquid-blob b" />
          <div className="liquid-blob c" />
          <div className="liquid-blob d" />
        </div>

        <SiteToast />
        <Walkthrough open={walkthroughOpen} onClose={() => setWalkthroughOpen(false)} />
        <Lightbox
          src={lightbox?.src ?? null}
          title={lightbox?.title}
          description={lightbox?.description}
          onClose={() => setLightbox(null)}
        />

        {/* Navigation */}
        <header className="sticky top-0 z-30 border-b border-white/50 bg-white/50 backdrop-blur-xl">
          <div className="relative z-10 max-w-6xl mx-auto px-5 h-14 flex items-center justify-between gap-3">
            <a href="#top" className="flex items-center gap-2.5">
              <img src="./assets/icon.png" alt="LSpoof+" className="w-7 h-7 rounded-lg" />
              <span className="font-semibold text-sm tracking-tight text-[#111827]">LSpoof+</span>
              <GlassBadge>v2.0.0</GlassBadge>
            </a>
            <div className="flex items-center gap-2 sm:gap-3">
              <a href="#showcase" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Showcase</a>
              <a href="#install" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Install</a>
              <a href={REPO_URL} target="_blank" rel="noreferrer" className="hidden sm:inline-flex text-xs font-medium text-[#4b5563] hover:text-[#111827] px-2 min-h-[36px] items-center">Source</a>
              <GlassButton size="sm" material="tinted" className="bg-[#0a84ff] !text-white" onClick={DOWNLOAD_ACTION}>
                Download .dylib
              </GlassButton>
            </div>
          </div>
        </header>

        <main id="top" className="relative z-10 flex-1 w-full">
          {/* Hero: real product, DotGrid map-grid behind the words */}
          <section className="relative isolate overflow-hidden px-5 pt-14 pb-20 sm:pt-20 sm:pb-24">
            <div className="hero-art" aria-hidden="true">
              <DotGrid
                dotSize={2}
                gap={22}
                baseColor="#8db0e6"
                activeColor="#0a84ff"
                proximity={150}
                strength={0.7}
                fade={0.55}
                opacity={0.6}
                intro={false}
                clickShock={false}
                mouseInteraction={true}
              />
            </div>
            <div className="hero-shade" aria-hidden="true" />

            <div className="relative z-10 max-w-6xl mx-auto grid grid-cols-1 lg:grid-cols-12 gap-12 items-center">
              <div className="lg:col-span-6 space-y-6">
                <div className="font-mono text-[11px] uppercase tracking-wider text-[#5b6478]">
                  iOS Tweak (.dylib) &bull; Free &amp; Open Source &bull; No Jailbreak
                </div>
                <h1 className="text-4xl sm:text-6xl font-bold tracking-[-0.04em] text-[#111827] leading-[1.05] text-wrap-balance">
                  <TextEffect per="word" preset="blur" speedReveal={1.1} speedSegment={0.7}>
                    Change your GPS location.
                  </TextEffect>
                  <span className="block text-[#6b7280] mt-1">
                    <TextEffect per="word" preset="blur" speedReveal={1.1} speedSegment={0.7} delay={0.18}>
                      Inside any sideloaded iPhone app.
                    </TextEffect>
                  </span>
                </h1>
                <p className="text-sm sm:text-base text-[#4b5563] max-w-xl leading-relaxed">
                  Works with LiveContainer, TrollStore, and Sideloadly. Tap the floating button or hold three fingers to drop a pin, follow a multi-stop route, draw your own path, and add natural GPS movement—no computer needed.
                </p>
                <div className="flex flex-wrap items-center gap-3 pt-1">
                  <GlassButton
                    size="xl"
                    material="tinted"
                    className="bg-[#0a84ff] !text-white"
                    icon={<span aria-hidden="true">→</span>}
                    iconPosition="end"
                    onClick={() => setWalkthroughOpen(true)}
                  >
                    See How It Works
                  </GlassButton>
                  <a
                    href="#install"
                    className="text-sm font-medium text-[#374151] hover:text-[#111827] px-3 min-h-[44px] inline-flex items-center"
                  >
                    How to Install →
                  </a>
                  <button
                    type="button"
                    onClick={DOWNLOAD_ACTION}
                    className="text-xs font-mono text-[#5b6478] hover:text-[#111827] underline underline-offset-4 min-h-[44px] inline-flex items-center cursor-pointer"
                  >
                    Download .dylib ↓
                  </button>
                </div>
                <div className="flex flex-wrap items-center gap-3 text-[11px] font-mono text-[#5b6478]">
                  <span>MIT License</span><span>&bull;</span>
                  <a href={VIRUSTOTAL_URL} target="_blank" rel="noreferrer" className="underline underline-offset-4 hover:text-[#111827]">VirusTotal</a>
                  <span>&bull;</span><span>iOS 14+</span>
                  <span>&bull;</span><CopyChecksum />
                </div>
              </div>

              <div className="lg:col-span-6 flex flex-col items-center">
                <HoverZoom src={SHOTS.dark} className="w-full flex justify-center">
                  <GlareHover
                    width="100%"
                    height="100%"
                    borderRadius="36px"
                    glareColor="#ffffff"
                    glareOpacity={0.28}
                    className="inline-flex justify-center"
                  >
                    <IPhone17ProMax
                      frameColor="graphite"
                      showStatusBar={false}
                      showHomeIndicator={false}
                      className="!p-0"
                      onScreenTap={() =>
                        setLightbox({
                          src: SHOTS.dark,
                          title: 'Location · Dark',
                          description: 'Spoofing active inside Life360 · click the island to resize it',
                        })
                      }
                    >
                      <div className="-mt-14 h-[calc(100%+3.5rem)] w-full">
                        <img
                          src={SHOTS.dark}
                          alt="LSpoof+ Location tab in dark mode inside Life360"
                          className="h-full w-full object-cover"
                        />
                      </div>
                    </IPhone17ProMax>
                  </GlareHover>
                </HoverZoom>
                <p className="mt-3 text-[11px] font-mono text-[#5b6478] text-center">
                  Real screenshot · click the screen to enlarge · LSpoof+ v2.0.0 inside Life360
                </p>
              </div>
            </div>
          </section>

          {/* Factual capability strip */}
          <div className="border-y border-white/60 bg-white/35 backdrop-blur-sm py-4">
            <Marquee pauseOnHover className="[--duration:34s]">
              {CAPABILITIES.map((c) => (
                <span key={c} className="px-6 text-xs sm:text-sm font-medium text-[#374151] whitespace-nowrap">
                  {c} <span className="text-[#0a84ff] ml-6">•</span>
                </span>
              ))}
            </Marquee>
          </div>

          {/* Appearance comparison */}
          <section id="showcase" className="max-w-6xl mx-auto px-5 py-20">
            <FadeContent blur duration={650}>
              <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 items-center">
                <div className="lg:col-span-6 flex flex-col items-center">
                  <ImageComparison className="relative aspect-[1170/2532] w-full max-w-[290px] rounded-[34px] overflow-hidden border-[6px] border-[#1a1a1e] shadow-[0_24px_60px_-20px_rgba(20,40,90,0.4)]">
                    <ImageComparisonImage
                      src={SHOTS.dark}
                      alt="LSpoof+ dark appearance"
                      position="left"
                    />
                    <ImageComparisonImage
                      src={SHOTS.drift}
                      alt="LSpoof+ light appearance"
                      position="right"
                    />
                    <ImageComparisonSlider className="compare-handle">
                      <span className="compare-knob" aria-hidden="true">↔</span>
                    </ImageComparisonSlider>
                  </ImageComparison>
                  <p className="mt-3 text-[11px] font-mono text-[#5b6478]">Drag to compare Light &amp; Dark appearance</p>
                </div>
                <div className="lg:col-span-6 space-y-5">
                  <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">Designed to belong</div>
                  <h2 className="text-3xl sm:text-4xl font-bold tracking-[-0.035em] text-[#111827] leading-[1.1] text-wrap-balance">
                    Feels like a built-in iOS menu.
                  </h2>
                  <ul className="space-y-3 text-sm text-[#4b5563]">
                    <li><strong className="text-[#111827]">Native grouped rows</strong> with iOS system colors, 44pt targets, and 16pt leading padding.</li>
                    <li><strong className="text-[#111827]">Light and Dark</strong> that follow your choice without stale cells or shadow artifacts.</li>
                    <li><strong className="text-[#111827]">Accessibility</strong>: Dynamic Type, Bold Text, Increase Contrast, VoiceOver labels, and Reduce Motion.</li>
                    <li><strong className="text-[#111827]">One motion language</strong>: consistent spring timing and prepared haptics across every tap.</li>
                  </ul>
                </div>
              </div>
            </FadeContent>
          </section>

          {/* Feature bento with real screenshots */}
          <section className="max-w-6xl mx-auto px-5 pb-20">
            <FadeContent blur duration={650}>
              <div className="space-y-2 mb-8">
                <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">What you can do</div>
                <h2 className="text-3xl sm:text-4xl font-bold tracking-[-0.035em] text-[#111827]">
                  The whole v2 toolkit.
                </h2>
              </div>
              <MagicBento
                items={BENTO_ITEMS}
                theme="light"
                glowColor="#0a84ff"
                columns={3}
                rowHeight={380}
                gap={16}
                radius={20}
                enableSpotlight={true}
                enableBorderGlow={false}
                clickEffect={true}
                style={{ '--mb-highlight': 'rgba(255,255,255,0.85)', '--mb-edge': 'rgba(24,24,27,0.08)' } as CSSProperties}
                onItemClick={(_item, index) => {
                  const entry = BENTO_ITEMS[index]
                  setLightbox({
                    src: BENTO_SHOTS[index] ?? '',
                    title: entry.title ?? '',
                    description: entry.description ?? '',
                  })
                }}
              />
            </FadeContent>
          </section>

          {/* Screenshot gallery */}
          <section className="max-w-6xl mx-auto px-5 pb-20">
            <FadeContent blur duration={650}>
              <div className="space-y-2 mb-8 flex flex-col sm:flex-row sm:items-end justify-between gap-3">
                <div>
                  <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">Gallery</div>
                  <h2 className="text-3xl sm:text-4xl font-bold tracking-[-0.035em] text-[#111827]">
                    Every screen, up close.
                  </h2>
                </div>
                <p className="text-xs text-[#5b6478]">Hover to zoom in, click any screen to open it full size.</p>
              </div>
              <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-4">
                {GALLERY_ITEMS.map((item) => (
                  <button
                    key={item.title}
                    type="button"
                    onClick={() => setLightbox({ src: item.image, title: item.title, description: item.description })}
                    className="text-left group cursor-pointer"
                    aria-label={`Open ${item.title} full size`}
                  >
                    <HoverZoom src={item.image} className="w-full">
                      <div className="aspect-[1170/2532] w-full overflow-hidden rounded-[20px] border-[4px] border-[#1b1b20] bg-[#0b0b0e] shadow-[0_14px_32px_-16px_rgba(20,40,90,0.4)] transition-transform duration-200 group-hover:-translate-y-1">
                        <img
                          src={item.image}
                          alt={item.title}
                          className="h-full w-full object-contain"
                          draggable={false}
                        />
                      </div>
                    </HoverZoom>
                    <div className="pt-2.5 px-1">
                      <div className="text-xs font-semibold text-[#111827]">{item.title}</div>
                      <div className="text-[10px] text-[#5b6478] mt-0.5 leading-snug">{item.description}</div>
                    </div>
                  </button>
                ))}
              </div>
            </FadeContent>
          </section>

          {/* Install */}
          <section id="install" className="max-w-4xl mx-auto px-5 pb-20 space-y-5">
            <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-4">
              <div className="space-y-1">
                <div className="font-mono text-[11px] uppercase tracking-wide text-[#5b6478]">Setup</div>
                <h2 className="text-2xl font-semibold tracking-tight text-[#111827]">How to install</h2>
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
              <TransitionPanel
                activeIndex={methodIndex[installMethod]}
                className="min-h-[210px]"
              >
                {(Object.keys(INSTALL_STEPS) as InstallMethod[]).map((key) => (
                  <div key={key}>
                    <h3 className="text-sm font-semibold text-[#111827] mb-3">{INSTALL_STEPS[key].title}</h3>
                    <ol className="space-y-2.5">
                      {INSTALL_STEPS[key].steps.map((step, i) => (
                        <li key={i} className="flex gap-3 text-xs text-[#374151] leading-relaxed">
                          <span className="font-mono text-[11px] text-[#6b7280] pt-0.5">{String(i + 1).padStart(2, '0')}</span>
                          <span>{step}</span>
                        </li>
                      ))}
                    </ol>
                  </div>
                ))}
              </TransitionPanel>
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
          <section className="max-w-4xl mx-auto px-5 pb-20 space-y-4">
            <h2 className="text-2xl font-semibold tracking-tight text-[#111827]">Questions</h2>
            <GlassAccordion tempo="quick">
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

          {/* Final CTA */}
          <section className="relative isolate overflow-hidden border-t border-white/60 bg-white/35 py-16">
            <div className="absolute inset-0 z-0 pointer-events-none" aria-hidden="true">
              <SparklesCore
                id="lspoof-cta-sparkles"
                background="transparent"
                minSize={0.4}
                maxSize={1.2}
                particleDensity={45}
                particleColor="#0a84ff"
                speed={0.5}
                className="h-full w-full"
              />
            </div>
            <div className="relative z-10 max-w-3xl mx-auto px-5 text-center space-y-5">
              <h2 className="text-3xl sm:text-4xl font-bold tracking-[-0.035em] text-[#111827]">
                Put any sideloaded app anywhere.
              </h2>
              <p className="text-sm text-[#4b5563]">Free, open source, no jailbreak. arm64, iOS 14+, 16 KB aligned, ad-hoc signed.</p>
              <div className="flex flex-wrap items-center justify-center gap-3">
                <GlassButton
                  size="lg"
                  material="tinted"
                  className="bg-[#0a84ff] !text-white"
                  onClick={DOWNLOAD_ACTION}
                >
                  Download LocationSpoofer.dylib
                </GlassButton>
                <a href={VIRUSTOTAL_URL} target="_blank" rel="noreferrer" className="text-xs font-mono text-[#5b6478] underline underline-offset-4 hover:text-[#111827] min-h-[44px] inline-flex items-center">
                  VirusTotal
                </a>
              </div>
              <div className="pt-2"><CopyChecksum /></div>
            </div>
          </section>
        </main>

        {/* Footer */}
        <footer className="relative z-10 border-t border-white/50 bg-white/40 backdrop-blur-xl py-7">
          <div className="max-w-6xl mx-auto px-5 flex flex-col sm:flex-row items-center justify-between gap-4 text-xs text-[#5b6478]">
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
