import { forwardRef, useEffect, useImperativeHandle, useRef, useState } from 'react'
import { GlassButton } from '@/components/liquid-glass'
import { GlassTabs } from '@/components/liquid-glass/glass-tabs'
import { GlassPopover, GlassPopoverContent } from '@/components/liquid-glass/glass-popover'
import { PopoverTrigger as RawPopoverTrigger } from '@ui-sdk/react/popover'
import { Switch } from '@/components/liquid-glass/controls/Switch'
import { RangeSlider } from '@/components/liquid-glass/controls/RangeSlider'
import { showToast as toast } from '@/components/SiteToast'

export type PhoneMockupHandle = {
  triggerFeature: (index: number) => void
}

type Tab = 'location' | 'route' | 'saved'
type City = { name: string; sub: string; lat: number; lon: number; x: number; y: number }

const CITIES: City[] = [
  { name: 'New York, NY', sub: '40.7128, -74.0060', lat: 40.7128, lon: -74.006, x: 50, y: 50 },
  { name: 'San Francisco, CA', sub: '37.7749, -122.4194', lat: 37.7749, lon: -122.4194, x: 26, y: 54 },
  { name: 'Tokyo Tower', sub: '35.6586, 139.7454', lat: 35.658581, lon: 139.745433, x: 76, y: 36 },
  { name: 'Central Park, NY', sub: '40.7812, -73.9665', lat: 40.7812, lon: -73.9665, x: 66, y: 68 },
]

const SPEEDS = [
  { name: 'Walk', kmh: 5, interval: 130 },
  { name: 'Jog', kmh: 8, interval: 95 },
  { name: 'Run', kmh: 12, interval: 70 },
  { name: 'Bike', kmh: 15, interval: 55 },
  { name: 'Drive', kmh: 50, interval: 30 },
]

const TabIcon = ({ name }: { name: 'pin' | 'route' | 'bookmark' }) => {
  if (name === 'pin') {
    return (
      <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
        <path d="M12 21s7-6.2 7-12a7 7 0 1 0-14 0c0 5.8 7 12 7 12Z" />
        <circle cx="12" cy="9" r="2.4" />
      </svg>
    )
  }
  if (name === 'route') {
    return (
      <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
        <circle cx="5" cy="18" r="2" /><circle cx="19" cy="6" r="2" /><path d="M7 18h6a4 4 0 0 0 0-8h-2a4 4 0 0 1 0-8h6" />
      </svg>
    )
  }
  return (
    <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
      <path d="M6 3h12v18l-6-4-6 4V3Z" />
    </svg>
  )
}

export const PhoneMockup = forwardRef<PhoneMockupHandle>(function PhoneMockup(_props, ref) {
  const [tab, setTab] = useState<Tab>('location')
  const [spoofOn, setSpoofOn] = useState(false)
  const [driftOn, setDriftOn] = useState(true)
  const [driftRadius, setDriftRadius] = useState(25)
  const [keepLast, setKeepLast] = useState(true)
  const [darkPhone, setDarkPhone] = useState(false)
  const [heading, setHeading] = useState(0)
  const [city, setCity] = useState<City>(CITIES[0])
  const [pin, setPin] = useState({ x: 50, y: 50 })
  const [speedIdx, setSpeedIdx] = useState(3)
  const [routeRunning, setRouteRunning] = useState(false)
  const [routeProgress, setRouteProgress] = useState(0)
  const [saved, setSaved] = useState(false)
  const [motionExpanded, setMotionExpanded] = useState(false)
  const [searchOpen, setSearchOpen] = useState(false)
  const [quickOpen, setQuickOpen] = useState(false)
  const [draggingPin, setDraggingPin] = useState(false)
  const mapRef = useRef<HTMLDivElement>(null)
  const savedTimer = useRef<ReturnType<typeof setTimeout> | null>(null)

  useEffect(() => {
    if (!routeRunning) return
    const id = setInterval(() => {
      setRouteProgress((p) => (p >= 100 ? 0 : p + 1))
    }, SPEEDS[speedIdx].interval)
    return () => clearInterval(id)
  }, [routeRunning, speedIdx])

  useEffect(() => {
    return () => {
      if (savedTimer.current) clearTimeout(savedTimer.current)
    }
  }, [])

  const handleSave = () => {
    setSaved(true)
    toast('Settings saved.')
    if (savedTimer.current) clearTimeout(savedTimer.current)
    savedTimer.current = setTimeout(() => setSaved(false), 1350)
  }

  const startRoute = () => {
    if (!spoofOn) {
      toast('Turn on Spoofing first to start a route.')
      return
    }
    setRouteRunning(true)
    toast('Moving along route...')
  }

  const pickCity = (next: City) => {
    setCity(next)
    setPin({ x: next.x, y: next.y })
    setSearchOpen(false)
    toast('Moved to ' + next.name)
  }

  useImperativeHandle(ref, () => ({
    triggerFeature(index: number) {
      if (index === 0) {
        setSpoofOn((v) => !v)
        setTab('location')
      } else if (index === 1) {
        setTab('location')
        setPin({ x: 50, y: 50 })
        setSearchOpen(true)
        toast('Tap or drag the pin anywhere on the map.')
      } else if (index === 2) {
        setTab('location')
        setDriftOn(true)
        toast('Drag the slider to adjust GPS drift.')
      } else if (index === 3) {
        setSpoofOn(true)
        setTab('route')
        setRouteRunning(true)
        toast('Following per-leg directions with real roads.')
      } else if (index === 4) {
        setTab('saved')
      }
    },
  }))

  const onMapPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    if (tab === 'route') return
    const rect = mapRef.current?.getBoundingClientRect()
    if (!rect) return
    const x = Math.max(8, Math.min(92, ((e.clientX - rect.left) / rect.width) * 100))
    const y = Math.max(14, Math.min(88, ((e.clientY - rect.top) / rect.height) * 100))
    setPin({ x, y })
    setDraggingPin(true)
    e.currentTarget.setPointerCapture(e.pointerId)
  }
  const onMapPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!draggingPin) return
    const rect = mapRef.current?.getBoundingClientRect()
    if (!rect) return
    const x = Math.max(8, Math.min(92, ((e.clientX - rect.left) / rect.width) * 100))
    const y = Math.max(14, Math.min(88, ((e.clientY - rect.top) / rect.height) * 100))
    setPin({ x, y })
  }
  const onMapPointerUp = () => setDraggingPin(false)

  const driftPx = Math.round(driftRadius * 0.85) + 22
  const statusText = tab === 'route' && routeRunning
    ? `Simulating · ${SPEEDS[speedIdx].kmh} km/h`
    : spoofOn ? 'Spoofing active' : 'Spoofing inactive'

  return (
    <div className="phone-stage flex justify-center">
      <div className="phone-bezel w-full max-w-[330px]">
        <div className={`phone-screen ${darkPhone ? 'dark' : ''}`}>
          <div className="dynamic-island" />

          <div className="app-sheet relative">
            <div className="sheet-grabber" />

            {/* Header — exact v2 order: title + close, search, map, tabs */}
            <div className="sheet-header">
              <div>
                <div className="sheet-title">Location Spoofer</div>
                <div className="sheet-subtitle">Choose where apps think you are</div>
              </div>
              <button
                type="button"
                className="sheet-close"
                aria-label="Close menu"
                onClick={() => toast('Pull the sheet down or hold 3 fingers to reopen.')}
              >
                &times;
              </button>
            </div>

            {tab === 'location' && (
              <GlassPopover open={searchOpen} onOpenChange={setSearchOpen}>
                <RawPopoverTrigger
                  render={
                    <button type="button" className="ios-search w-[calc(100%-16px)]" aria-label="Search city or coordinates">
                      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
                        <circle cx="11" cy="11" r="7" /><path d="m20 20-3.8-3.8" />
                      </svg>
                      <span className="truncate flex-1 text-left">Search city, address, or landmark</span>
                    </button>
                  }
                />
                <GlassPopoverContent side="bottom" align="center" className="w-[280px] p-1">
                  <div className="text-[10px] font-semibold uppercase tracking-wide opacity-50 px-2 py-1.5">Suggestions</div>
                  {CITIES.map((c) => (
                    <button
                      key={c.name}
                      type="button"
                      onClick={() => pickCity(c)}
                      className="w-full text-left px-2 py-2 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10 flex items-center justify-between"
                    >
                      <span className="font-medium">{c.name}</span>
                      <span className="font-mono text-[10px] opacity-55">{c.sub}</span>
                    </button>
                  ))}
                </GlassPopoverContent>
              </GlassPopover>
            )}

            {/* Map with status pill, drift circle, pin, route path, hint */}
            <div
              ref={mapRef}
              className={`ios-map ${tab === 'route' ? 'route-mode' : ''}`}
              onPointerDown={onMapPointerDown}
              onPointerMove={onMapPointerMove}
              onPointerUp={onMapPointerUp}
              onPointerCancel={onMapPointerUp}
              role="application"
              aria-label="Interactive location map"
            >
              <svg className="map-road" viewBox="0 0 300 232" fill="none" preserveAspectRatio="none">
                <path d="M -10 62 Q 95 82 155 42 T 310 78" stroke="rgba(120,140,170,0.28)" strokeWidth="7" strokeLinecap="round" />
                <path d="M 78 -10 L 108 242" stroke="rgba(120,140,170,0.22)" strokeWidth="5" />
                <path d="M 225 -10 L 188 242" stroke="rgba(120,140,170,0.22)" strokeWidth="5" />
                <path d="M 0 165 L 300 165" stroke="rgba(120,140,170,0.2)" strokeWidth="4" />
                {tab === 'route' && (
                  <>
                    <path d="M 48 176 Q 140 48 252 66" stroke="#0A84FF" strokeWidth="3.5" strokeLinecap="round" />
                    <circle cx="48" cy="176" r="5" fill="#30D158" stroke="#fff" strokeWidth="1.5" />
                    <circle cx="252" cy="66" r="5" fill="#FF3B30" stroke="#fff" strokeWidth="1.5" />
                    {routeRunning && (
                      <circle
                        cx={48 + (252 - 48) * (routeProgress / 100)}
                        cy={176 + (66 - 176) * (routeProgress / 100)}
                        r="6"
                        fill="#fff"
                        stroke="#0A84FF"
                        strokeWidth="3"
                      />
                    )}
                  </>
                )}
              </svg>

              {tab === 'location' && driftOn && (
                <div
                  className="map-drift"
                  style={{ left: `${pin.x}%`, top: `${pin.y}%`, width: driftPx, height: driftPx }}
                />
              )}

              {tab === 'location' && (
                <svg
                  className="map-pin"
                  style={{ left: `${pin.x}%`, top: `${pin.y}%` }}
                  width="26"
                  height="26"
                  viewBox="0 0 24 24"
                  fill="#FF3B30"
                  aria-hidden="true"
                >
                  <path d="M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7Zm0 9.5a2.5 2.5 0 1 1 0-5 2.5 2.5 0 0 1 0 5Z" />
                </svg>
              )}

              <div className={`map-status-pill ${spoofOn ? 'active' : ''}`}>
                <span className={`status-dot ${spoofOn ? 'on' : ''}`} />
                <span>{statusText}</span>
                {spoofOn && <span className="font-bold text-[#ff453a]">· Stop</span>}
              </div>

              <div className="map-hint">
                {tab === 'route'
                  ? routeRunning ? 'Simulation in progress' : 'Tap Get Route Directions'
                  : 'Tap map or drag pin'}
              </div>
            </div>

            {/* 3-tab segmented control below the map — app order */}
            <div className="px-4 mb-3">
              <GlassTabs<Tab>
                aria-label="Menu tab"
                value={tab}
                onValueChange={setTab}
                size="sm"
                className="w-full"
                options={[
                  { value: 'location', label: 'Location' },
                  { value: 'route', label: 'Route' },
                  { value: 'saved', label: 'Saved' },
                ]}
              />
            </div>

            {/* LOCATION TAB */}
            {tab === 'location' && (
              <div className="space-y-3">
                <div className="ios-group">
                  <div className="ios-row" onClick={() => setSpoofOn((v) => !v)} style={{ cursor: 'pointer' }}>
                    <div className="flex items-center gap-2.5">
                      <span className={`status-dot ${spoofOn ? 'on' : ''}`} style={{ width: 10, height: 10 }} />
                      <div>
                        <div className="ios-row-title">{spoofOn ? 'Spoofing Active' : 'Spoofing Inactive'}</div>
                        <div className="ios-row-sub">Apps receive your chosen GPS coordinates</div>
                      </div>
                    </div>
                    <Switch checked={spoofOn} onChange={setSpoofOn} label="" size="md" color="#30D158" />
                  </div>
                  <div className="ios-row">
                    <div>
                      <div className="ios-row-title">Selected Location</div>
                      <div className="ios-row-sub font-mono text-[10px]">{city.sub}</div>
                    </div>
                    <span className="text-[11px] font-medium opacity-60">{city.name}</span>
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Latitude</span>
                    <span className="ios-well w-28 text-right">{city.lat.toFixed(6)}</span>
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Longitude</span>
                    <span className="ios-well w-28 text-right">{city.lon.toFixed(6)}</span>
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Altitude</span>
                    <span className="ios-well w-28 text-right">0 m</span>
                  </div>
                </div>

                <div className="ios-section-label">BEARING &amp; DIRECTION</div>
                <div className="ios-group">
                  <div className="ios-row ios-row-stack gap-1.5">
                    <div className="flex items-center justify-between">
                      <span className="ios-row-title">Heading</span>
                      <span className="font-mono text-[11px] opacity-60">{heading}° N</span>
                    </div>
                    <input
                      type="range"
                      min="0"
                      max="359"
                      value={heading}
                      onChange={(e) => setHeading(Number(e.target.value))}
                      className="w-full accent-[#0A84FF] h-1.5 cursor-pointer"
                      aria-label="Heading"
                    />
                  </div>
                </div>

                <div className="ios-section-label">GPS DRIFT</div>
                <div className="ios-group">
                  <div className="ios-row">
                    <span className="ios-row-title">GPS Drift</span>
                    <Switch checked={driftOn} onChange={setDriftOn} label="" size="sm" color="#AF52DE" />
                  </div>
                  {driftOn && (
                    <>
                      <div className="px-4 py-2">
                        <RangeSlider
                          value={driftRadius}
                          onChange={setDriftRadius}
                          min={5}
                          max={150}
                          step={5}
                          label="Drift Radius"
                          size="sm"
                          color="#AF52DE"
                        />
                      </div>
                      <div className="ios-row">
                        <div>
                          <div className="ios-row-title">Drift Pattern</div>
                          <div className="ios-row-sub">Natural drift</div>
                        </div>
                        <span className="text-[11px] opacity-45">›</span>
                      </div>
                    </>
                  )}
                </div>

                <div className="ios-section-label">PREFERENCES</div>
                <div className="ios-group">
                  <div className="ios-row">
                    <span className="ios-row-title">Units</span>
                    <span className="text-[11px] opacity-60">Automatic</span>
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Floating Button</span>
                    <Switch checked={true} onChange={() => {}} label="" size="sm" color="#30D158" />
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Keep Last Location</span>
                    <Switch checked={keepLast} onChange={setKeepLast} label="" size="sm" color="#30D158" />
                  </div>
                  <div className="ios-row">
                    <span className="ios-row-title">Appearance</span>
                    <button
                      type="button"
                      onClick={() => setDarkPhone((v) => !v)}
                      className="text-[11px] font-medium text-[#0A84FF] px-2 py-1 rounded-lg hover:bg-black/5 dark:hover:bg-white/10"
                    >
                      {darkPhone ? 'Dark' : 'Light'} ›
                    </button>
                  </div>
                </div>

                <div className="ios-section-label">SAFETY</div>
                <div className="ios-group">
                  <div className="ios-row">
                    <div>
                      <div className="ios-row-title">Disable Spoofing Near Safe Zone</div>
                      <div className="ios-row-sub">Use your real GPS</div>
                    </div>
                    <Switch checked={false} onChange={() => {}} label="" size="sm" />
                  </div>
                </div>

                <div className="ios-section-label">ACTIONS</div>
                <div className="ios-group">
                  <div className="ios-row"><span className="ios-row-title">Schedule Location</span><span className="opacity-40">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Move by Hand / Joystick</span><span className="opacity-40">›</span></div>
                </div>
                <button type="button" onClick={handleSave} className={`ios-primary-btn ${saved ? '!bg-[#30D158]' : ''}`}>
                  {saved ? '✓ Settings Saved' : 'Save Settings'}
                </button>
                {spoofOn && (
                  <button type="button" onClick={() => setSpoofOn(false)} className="ios-primary-btn !bg-[#ff453a]/15 !text-[#ff453a]">
                    Stop Spoofing
                  </button>
                )}
              </div>
            )}

            {/* ROUTE TAB */}
            {tab === 'route' && (
              <div className="space-y-3">
                <div className="ios-group">
                  <div className="ios-row">
                    <div>
                      <div className="ios-row-title">Start</div>
                      <div className="ios-row-sub">Union Square, San Francisco</div>
                    </div>
                    <span className="text-[11px] font-semibold text-[#30D158]">●</span>
                  </div>
                  <div className="ios-row">
                    <div>
                      <div className="ios-row-title">Stop 1</div>
                      <div className="ios-row-sub">Golden Gate Park · Wait 30s</div>
                    </div>
                    <span className="text-[11px] font-semibold text-[#0A84FF]">1</span>
                  </div>
                  <div className="ios-row">
                    <div>
                      <div className="ios-row-title">Destination</div>
                      <div className="ios-row-sub">Golden Gate Bridge</div>
                    </div>
                    <span className="text-[11px] font-semibold text-[#FF3B30]">●</span>
                  </div>
                  <div className="ios-row text-[#30D158] font-medium">+ Add Stop</div>
                  <div className="ios-row text-[#FF3B30]">Clear Route</div>
                </div>

                <div className="ios-section-label">ROUTE CONTROLS</div>
                <div className="ios-group">
                  <div className="ios-row">
                    <span className="ios-row-title">{routeRunning ? `${SPEEDS[speedIdx].name} · ${routeProgress}% left` : 'Get Route Directions'}</span>
                    {routeRunning && <span className="font-mono text-[11px] opacity-60">{SPEEDS[speedIdx].kmh} km/h</span>}
                  </div>
                  {routeRunning && (
                    <div className="px-4 pb-2">
                      <div className="h-1.5 rounded-full bg-black/10 dark:bg-white/15 overflow-hidden">
                        <div className="h-full bg-[#30D158] transition-all duration-100" style={{ width: `${routeProgress}%` }} />
                      </div>
                    </div>
                  )}
                </div>
                {!routeRunning ? (
                  <button type="button" onClick={startRoute} className="ios-primary-btn">
                    Get Route Directions
                  </button>
                ) : (
                  <>
                    <button type="button" onClick={() => setRouteRunning(false)} className="ios-primary-btn">
                      Pause / Resume
                    </button>
                    <div className="flex gap-2 px-4">
                      <GlassButton size="sm" className="flex-1" onClick={() => setSpeedIdx((i) => Math.max(0, i - 1))}>Slower</GlassButton>
                      <GlassButton size="sm" className="flex-1" onClick={() => setSpeedIdx((i) => Math.min(SPEEDS.length - 1, i + 1))}>Faster</GlassButton>
                      <GlassButton size="sm" className="flex-1" onClick={() => setRouteRunning(false)}>Hold</GlassButton>
                    </div>
                  </>
                )}

                <div className="ios-section-label">TRANSPORT &amp; SPEED</div>
                <div className="ios-group">
                  <GlassPopover>
                    <RawPopoverTrigger
                      render={
                        <div className="ios-row cursor-pointer">
                          <span className="ios-row-title">Speed</span>
                          <span className="text-[11px] font-medium text-[#0A84FF]">{SPEEDS[speedIdx].name} ({SPEEDS[speedIdx].kmh} km/h) ▾</span>
                        </div>
                      }
                    />
                    <GlassPopoverContent side="bottom" align="end" className="w-40 p-1">
                      {SPEEDS.map((s, i) => (
                        <button
                          key={s.name}
                          type="button"
                          onClick={() => setSpeedIdx(i)}
                          className="w-full text-left px-2 py-1.5 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10 flex justify-between"
                        >
                          <span>{s.name}</span><span className="opacity-55 font-mono text-[10px]">{s.kmh} km/h</span>
                        </button>
                      ))}
                    </GlassPopoverContent>
                  </GlassPopover>
                </div>

                <div className="ios-section-label">MOTION &amp; SPEED</div>
                <div className="ios-group">
                  <div className="ios-row cursor-pointer" onClick={() => setMotionExpanded((v) => !v)}>
                    <div>
                      <div className="ios-row-title">Motion &amp; Speed</div>
                      <div className="ios-row-sub">{SPEEDS[speedIdx].kmh} km/h · Smooth · lights on</div>
                    </div>
                    <span className="opacity-45">{motionExpanded ? '⌃' : '⌄'}</span>
                  </div>
                  {motionExpanded && (
                    <>
                      <div className="ios-row"><span className="ios-row-title">Smooth Motion</span><Switch checked={true} onChange={() => {}} label="" size="sm" /></div>
                      <div className="ios-row"><span className="ios-row-title">Motion Style</span><span className="text-[11px] opacity-60">Normal ›</span></div>
                      <div className="ios-row"><span className="ios-row-title">Finish In…</span><span className="opacity-45">›</span></div>
                    </>
                  )}
                </div>

                <div className="ios-section-label">ROUTE TOOLS</div>
                <div className="ios-group">
                  <div className="ios-row"><span className="ios-row-title">Draw Direct Path</span><span className="opacity-45">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Look Up Real Roads</span><span className="opacity-45">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Save Route</span><span className="opacity-45">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Import Track or Map Link</span><span className="opacity-45">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Record Real Route</span><span className="opacity-45">›</span></div>
                </div>
              </div>
            )}

            {/* SAVED TAB */}
            {tab === 'saved' && (
              <div className="space-y-3">
                <div className="flex items-center justify-between px-5 pt-1">
                  <span className="ios-section-label !m-0">SAVED BOOKMARKS</span>
                  <div className="flex gap-3 text-[11px] font-medium text-[#0A84FF]">
                    <button type="button" onClick={() => setSearchOpen(true)} aria-label="Filter bookmarks">⌕</button>
                    <button type="button">Edit</button>
                  </div>
                </div>
                <div className="ios-group">
                  {CITIES.slice(0, 3).map((c) => (
                    <div
                      key={c.name}
                      className="ios-row cursor-pointer hover:bg-black/5 dark:hover:bg-white/5"
                      onClick={() => pickCity(c)}
                    >
                      <div>
                        <div className="ios-row-title">{c.name}</div>
                        <div className="ios-row-sub font-mono text-[10px]">{c.sub}</div>
                      </div>
                      <span className="px-2.5 py-1 rounded-lg bg-[#0A84FF] text-white text-[10px] font-semibold">Select</span>
                    </div>
                  ))}
                </div>
                <div className="ios-section-label">SAVED ROUTES</div>
                <div className="ios-group">
                  <div className="ios-row"><div><div className="ios-row-title">Golden Gate Loop</div><div className="ios-row-sub">3 stops · tap to open in Route</div></div><span className="opacity-45">›</span></div>
                </div>
                <div className="ios-section-label">RECENT LOCATIONS</div>
                <div className="ios-group">
                  <div className="ios-row"><div><div className="ios-row-title">Times Square</div><div className="ios-row-sub font-mono text-[10px]">40.758896, -73.985131</div></div><span className="opacity-45">›</span></div>
                </div>
                <div className="ios-section-label">BACKUP</div>
                <div className="ios-group">
                  <div className="ios-row"><span className="ios-row-title">Export Backup</span><span className="opacity-45">›</span></div>
                  <div className="ios-row"><span className="ios-row-title">Restore Backup</span><span className="opacity-45">›</span></div>
                </div>
              </div>
            )}
          </div>

          {/* Floating status button on host screen */}
          <GlassPopover open={quickOpen} onOpenChange={setQuickOpen}>
            <RawPopoverTrigger
              render={
                <button
                  type="button"
                  className={`float-btn ${spoofOn ? 'active' : ''}`}
                  aria-label="LSpoof+ floating button"
                >
                  <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" aria-hidden="true">
                    <path d="M12 21s7-6.2 7-12a7 7 0 1 0-14 0c0 5.8 7 12 7 12Z" />
                    <circle cx="12" cy="9" r="2.5" />
                  </svg>
                  {routeRunning && (
                    <svg className="float-ring" viewBox="0 0 56 56" aria-hidden="true">
                      <circle cx="28" cy="28" r="25" fill="none" stroke="#30D158" strokeWidth="2.5"
                        strokeDasharray={`${(routeProgress / 100) * 157} 157`} transform="rotate(-90 28 28)" />
                    </svg>
                  )}
                </button>
              }
            />
            <GlassPopoverContent side="top" align="end" className="w-48 p-1.5">
              <div className="text-[10px] font-semibold uppercase tracking-wide opacity-50 px-2 py-1">LSpoof+ Quick Actions</div>
              <button type="button" className="w-full text-left px-2 py-1.5 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10" onClick={() => { setSpoofOn(true); setQuickOpen(false); toast('Resumed route.') }}>Resume Route</button>
              <button type="button" className="w-full text-left px-2 py-1.5 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10" onClick={() => { setRouteRunning((v) => !v); setQuickOpen(false); }}>{routeRunning ? 'Pause' : 'Start Route'}</button>
              <button type="button" className="w-full text-left px-2 py-1.5 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10" onClick={() => { setSpoofOn(false); setRouteRunning(false); setQuickOpen(false); toast('Spoofing turned off.') }}>Turn off</button>
              <button type="button" className="w-full text-left px-2 py-1.5 rounded-lg text-xs hover:bg-black/5 dark:hover:bg-white/10" onClick={() => { setQuickOpen(false); toast('Open LSpoof+') }}>Open LSpoof+</button>
            </GlassPopoverContent>
          </GlassPopover>
        </div>
      </div>
    </div>
  )
})
