const TEAM = {
  red: {main: "#ff5d72", dark: "#b72d55", light: "#ffbac1", ink: "#641d3b"},
  blue: {main: "#43a8ff", dark: "#2465c7", light: "#b9e4ff", ink: "#173b7a"}
}

const GAME_SHOW_AVATARS = {
  lion_formal: "01_lion_formal.png", fox_formal: "02_fox_formal.png",
  owl_formal: "03_owl_formal.png", bear_formal: "04_bear_formal.png",
  wolf_formal: "05_wolf_formal.png", stag_formal: "06_stag_formal.png",
  tiger_formal: "07_tiger_formal.png", eagle_formal: "08_eagle_formal.png",
  fox_feminine: "09_fox_feminine.png", lioness_feminine: "10_lioness_feminine.png",
  owl_feminine: "11_owl_feminine.png", rabbit_feminine: "12_rabbit_feminine.png",
  panther_feminine: "13_panther_feminine.png", swan_feminine: "14_swan_feminine.png",
  deer_feminine: "15_deer_feminine.png", wolf_feminine: "16_wolf_feminine.png"
}

const FRUIT_AVATARS = {
  strawberry_bear: "01_strawberry_bear.png", banana_monkey: "02_banana_monkey.png",
  blueberry_bunny: "03_blueberry_bunny.png", orange_fox: "04_orange_fox.png",
  apple_cat: "05_apple_cat.png", grape_mouse: "06_grape_mouse.png",
  lemon_chick: "07_lemon_chick.png", pear_penguin: "08_pear_penguin.png",
  kiwi_koala: "09_kiwi_koala.png", watermelon_frog: "10_watermelon_frog.png",
  peach_pig: "11_peach_pig.png", pineapple_hedgehog: "12_pineapple_hedgehog.png",
  cherry_hamster: "13_cherry_hamster.png", coconut_otter: "14_coconut_otter.png",
  mango_dog: "15_mango_dog.png", raspberry_raccoon: "16_raspberry_raccoon.png",
  avocado_turtle: "17_avocado_turtle.png", plum_owl: "18_plum_owl.png"
}

const LEGACY_AVATARS = {
  owl: "03_owl_formal.png", fox: "02_fox_formal.png", lion: "01_lion_formal.png",
  tiger: "07_tiger_formal.png", bear: "04_bear_formal.png", rabbit: "12_rabbit_feminine.png"
}

const KNIGHT_ASSET_VERSION = "dragon-teamwork-20261006"
const knightAssetPath = filename =>
  `/images/recently_knighted/${filename}?v=${KNIGHT_ASSET_VERSION}`

const KNIGHT_ASSETS = {
  armor: knightAssetPath("knight-direction-right.png"),
  sword: knightAssetPath("sword-right.png"),
  bow: knightAssetPath("bow-right.png"),
  arrow: knightAssetPath("arrow-right.png"),
  shield: knightAssetPath("shield-right.png"),
  dragon: knightAssetPath("dragon-boss.png")
}

const SWORD_RANGE = 12
const SWORD_SWING_START = -0.76
const SWORD_SWING_END = 0.76
const BOW_RELEASE_DELAY_SECONDS = 0.06
const BOW_MIN_FLIGHT_SECONDS = 0.44
const BOW_MAX_FLIGHT_SECONDS = 0.62
const BOW_IMPACT_HOLD_SECONDS = 0.28
const BOW_EMBED_HOLD_SECONDS = 2.6
const BOW_GRASS_HOLD_SECONDS = 2.6
const BOW_GRASS_DROP_PIXELS = 20
const BOW_FULL_DRAW_MS = 1500
const HEAL_COOLDOWN_MS = 15000
const BOW_DRAW_DEADZONE_MS = 80
const DRAGON_MAX_HEALTH = 1200

const clamp = (value, min, max) => Math.max(min, Math.min(max, value))
const healingCharge = lastHealAt => {
  if (!lastHealAt) return 1

  const lastHealTime = Date.parse(lastHealAt)
  if (Number.isNaN(lastHealTime)) return 1

  return clamp((Date.now() - lastHealTime) / HEAL_COOLDOWN_MS, 0, 1)
}
const lerp = (from, to, amount) => from + (to - from) * amount
const lerpAngle = (from, to, amount) =>
  from + Math.atan2(Math.sin(to - from), Math.cos(to - from)) * amount
const uprightPerpendicularAngle = facingAngle => {
  const clockwise = facingAngle - Math.PI / 2
  const counterclockwise = facingAngle + Math.PI / 2
  return Math.sin(clockwise) <= Math.sin(counterclockwise) ? clockwise : counterclockwise
}
const easeOutCubic = value => 1 - Math.pow(1 - value, 3)
const easeInOutCubic = value => value < 0.5
  ? 4 * value * value * value
  : 1 - Math.pow(-2 * value + 2, 3) / 2
const easeOutBack = value => {
  const overshoot = 1.70158
  return 1 + (overshoot + 1) * Math.pow(value - 1, 3) + overshoot * Math.pow(value - 1, 2)
}
const bowDrawStrength = age => clamp(
  (age - BOW_DRAW_DEADZONE_MS) / (BOW_FULL_DRAW_MS - BOW_DRAW_DEADZONE_MS),
  0,
  1
)
const projectileDuration = event => lerp(
  BOW_MIN_FLIGHT_SECONDS,
  BOW_MAX_FLIGHT_SECONDS,
  clamp(Number(event?.draw_strength) || 0, 0, 1)
)
const projectileImpactDelay = event =>
  (BOW_RELEASE_DELAY_SECONDS + projectileDuration(event)) * 1000

function avatarPath(key) {
  if (FRUIT_AVATARS[key]) return `/images/avatars/fruit_friends/${FRUIT_AVATARS[key]}`
  return `/images/avatars/${GAME_SHOW_AVATARS[key] || LEGACY_AVATARS[key] || "03_owl_formal.png"}`
}

function roundedRect(context, x, y, width, height, radius, fill, stroke, lineWidth = 1) {
  context.beginPath()
  context.roundRect(x, y, width, height, radius)
  if (fill) { context.fillStyle = fill; context.fill() }
  if (stroke) { context.strokeStyle = stroke; context.lineWidth = lineWidth; context.stroke() }
}

class KnightArena {
  constructor(element) {
    this.element = element
    this.canvas = document.createElement("canvas")
    this.canvas.setAttribute("aria-hidden", "true")
    this.canvas.className = "block size-full"
    this.element.appendChild(this.canvas)
    this.context = this.canvas.getContext("2d")
    this.skyLayer = document.createElement("canvas")
    this.islandLayer = document.createElement("canvas")
    this.state = {players: {}}
    this.players = new Map()
    this.images = new Map()
    this.gameImages = new Map()
    this.particles = []
    this.projectiles = []
    this.impactRings = []
    this.lastEventId = null
    this.aliveCounts = {red: 0, blue: 0}
    this.reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.lastFrame = performance.now()
    this.lastPaint = 0
    this.resizeObserver = new ResizeObserver(() => this.resize())
    this.resizeObserver.observe(element)
    this.loadGameAssets()
    this.resize()
    this.frame = this.frame.bind(this)
    this.animationFrame = requestAnimationFrame(this.frame)
  }

  resize() {
    const bounds = this.element.getBoundingClientRect()
    if (!bounds.width || !bounds.height) return
    this.width = bounds.width
    this.height = bounds.height
    const ratio = Math.min(window.devicePixelRatio || 1, 1.5)
    this.pixelRatio = ratio
    this.canvas.width = Math.round(bounds.width * ratio)
    this.canvas.height = Math.round(bounds.height * ratio)
    this.context.setTransform(ratio, 0, 0, ratio, 0, 0)
    this.cacheStaticLayers(ratio)
  }

  cacheStaticLayers(ratio) {
    for (const layer of [this.skyLayer, this.islandLayer]) {
      layer.width = Math.round(this.width * ratio)
      layer.height = Math.round(this.height * ratio)
      layer.getContext("2d").setTransform(ratio, 0, 0, ratio, 0, 0)
    }

    this.drawSky(this.skyLayer.getContext("2d"))
    this.drawIsland(this.islandLayer.getContext("2d"))
  }

  update(state) {
    const previousDragon = this.state.dragon
    this.state = state || {players: {}}
    const incoming = this.state.players || {}
    const event = this.state.last_event

    const updateTime = performance.now()
    const dragon = this.state.dragon
    if (dragon?.status === "active" && previousDragon?.status !== "active") {
      this.dragonSummonedAt = updateTime
    }
    if (dragon?.phase === "telegraph" && previousDragon?.phase !== "telegraph") {
      this.dragonTelegraphAt = updateTime
    }
    if (dragon?.phase === "active" && previousDragon?.phase === "telegraph") {
      this.dragonAttackAt = updateTime
    }
    if (dragon && previousDragon && Number(dragon.health) < Number(previousDragon.health)) {
      this.dragonHitAt = updateTime
      this.dragonHitDamage = Number(previousDragon.health) - Number(dragon.health)
    }
    if (dragon?.armor_broken_until &&
      dragon.armor_broken_until !== previousDragon?.armor_broken_until) {
      this.dragonArmorBreakAt = updateTime
    }
    if (dragon?.status === "defeated" && previousDragon?.status !== "defeated") {
      this.dragonDefeatedAt = updateTime
    }
    Object.entries(incoming).forEach(([id, player]) => {
      const current = this.players.get(id)
      if (current) {
        if (player.last_attack_at && player.last_attack_at !== current.lastAttackAt) {
          current.attackStartedAt = updateTime
          if (player.weapon === "bow") current.bowReleasedAt = updateTime
        }
        if (player.last_heal_at && player.last_heal_at !== current.lastHealAt) {
          current.healStartedAt = updateTime
        }
        if (player.weapon !== current.data.weapon) {
          current.swapStartedAt = updateTime
        }
        if (player.blocking && !current.data.blocking) {
          current.blockStartedAt = updateTime
        }
        if (player.bow_draw_started_at && player.bow_draw_started_at !== current.data.bow_draw_started_at) {
          current.bowDrawStartedAt = updateTime
          current.bowReleasedAt = null
        } else if (!player.bow_draw_started_at) {
          current.bowDrawStartedAt = null
        }
        if (player.health <= 0 && current.data.health > 0) {
          const projectileDelay = event?.weapon === "bow" && event.target === player.username
            ? projectileImpactDelay(event)
            : 0
          current.defeatedStartedAt = updateTime + projectileDelay
        }
        current.targetX = Number(player.x) || 50
        current.targetY = Number(player.y) || 50
        current.data = player
        current.lastAttackAt = player.last_attack_at
        current.lastHealAt = player.last_heal_at
      } else {
        this.players.set(id, {
          x: Number(player.x) || 50,
          y: Number(player.y) || 50,
          targetX: Number(player.x) || 50,
          targetY: Number(player.y) || 50,
          data: player,
          phase: Math.random() * Math.PI * 2,
          lastAttackAt: player.last_attack_at,
          lastHealAt: player.last_heal_at,
          attackStartedAt: player.last_attack_at ? updateTime : null,
          healStartedAt: null,
          swapStartedAt: null,
          blockStartedAt: null,
          bowDrawStartedAt: player.bow_draw_started_at ? updateTime : null,
          bowReleasedAt: player.weapon === "bow" && player.last_attack_at ? updateTime : null,
          hitStartedAt: null,
          hitStrength: 1,
          hitVector: {x: 0, y: 0},
          lastDustAt: 0,
          defeatedStartedAt: player.health <= 0 ? updateTime : null
        })
      }
      this.loadAvatar(player.avatar)
    })

    for (const id of this.players.keys()) {
      if (!incoming[id]) this.players.delete(id)
    }

    this.aliveCounts = Object.values(incoming).reduce((counts, player) => {
      if (player.health > 0 && counts[player.team] !== undefined) counts[player.team] += 1
      return counts
    }, {red: 0, blue: 0})

    if (event?.id !== undefined && event.id !== this.lastEventId) {
      this.lastEventId = event.id
      this.addImpact(event)
    }
  }

  loadAvatar(key) {
    if (this.images.has(key)) return
    const image = new Image()
    image.decoding = "async"
    image.src = avatarPath(key)
    this.images.set(key, image)
  }

  loadGameAssets() {
    Object.entries(KNIGHT_ASSETS).forEach(([name, path]) => {
      const image = new Image()
      image.decoding = "async"
      image.src = path
      this.gameImages.set(name, image)
    })
  }

  gameImage(name) {
    const image = this.gameImages.get(name)
    return image?.complete && image.naturalWidth ? image : null
  }

  orientToFacing(context, facingX, facingY) {
    const mirrored = facingX < -0.001
    context.rotate(mirrored
      ? Math.atan2(-facingY, -facingX)
      : Math.atan2(facingY, facingX))
    if (mirrored) context.scale(-1, 1)
    return mirrored
  }

  arenaPoint(x, y) {
    const marginX = Math.max(42, this.width * 0.075)
    const top = Math.max(72, this.height * 0.16)
    return {
      x: marginX + (this.width - marginX * 2) * clamp(x, 0, 100) / 100,
      y: top + (this.height - top - 46) * clamp(y, 0, 100) / 100
    }
  }

  arenaRect(rect) {
    const start = this.arenaPoint(rect.x, rect.y)
    const end = this.arenaPoint(rect.x + rect.width, rect.y + rect.height)
    return {x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y}
  }

  rangePixels(range, facingX, facingY) {
    const marginX = Math.max(42, this.width * 0.075)
    const top = Math.max(72, this.height * 0.16)
    const xUnit = (this.width - marginX * 2) / 100
    const yUnit = (this.height - top - 46) / 100
    return range * Math.hypot(facingX * xUnit, facingY * yUnit)
  }

  swordReachPixels(facingX, facingY) {
    return this.rangePixels(SWORD_RANGE, facingX, facingY)
  }

  addImpact(event) {
    if (event.weapon === "bow") {
      const projectileEvent = this.resolveProjectileEvent(event)
      if (!projectileEvent) return

      this.projectiles.push({
        event: projectileEvent,
        elapsed: 0,
        delay: BOW_RELEASE_DELAY_SECONDS,
        duration: projectileDuration(projectileEvent),
        impacted: false
      })
      if (this.projectiles.length > 24) this.projectiles.shift()
      return
    }

    this.spawnImpact(event)
  }

  resolveProjectileEvent(event) {
    const attacker = [...this.players.values()].find(player => player.data.username === event.attacker)
    const target = [...this.players.values()].find(player => player.data.username === event.target)
    const eventNumber = (value, fallback) => {
      const number = Number(value)
      return Number.isFinite(number) ? number : fallback
    }
    const attackerX = eventNumber(event.attacker_x, attacker?.x)
    const attackerY = eventNumber(event.attacker_y, attacker?.y)
    if (!Number.isFinite(attackerX) || !Number.isFinite(attackerY)) return null

    const facingX = eventNumber(attacker?.data.facing_x, attacker?.data.team === "red" ? 1 : -1)
    const facingY = eventNumber(attacker?.data.facing_y, 0)
    const targetX = eventNumber(event.target_x, target?.x ?? clamp(attackerX + facingX * 55, 0, 100))
    const targetY = eventNumber(event.target_y, target?.y ?? clamp(attackerY + facingY * 55, 0, 100))

    return {...event, attacker_x: attackerX, attacker_y: attackerY, target_x: targetX, target_y: targetY}
  }

  spawnImpact(event) {
    if (event.type === "projectile_miss") return
    if (event.type === "heal" && Array.isArray(event.targets)) {
      event.targets.forEach(target => this.spawnImpact({
        ...event,
        targets: null,
        target: target.username,
        target_x: target.x,
        target_y: target.y,
        amount: target.amount
      }))
      return
    }

    const now = performance.now()
    const blocking = event.type === "blocked" || event.type === "dragon_miss"
    this.impactStartedAt = now
    this.impactStrength = blocking ? 0.45 : 1
    this.startPlayerReaction(event)
    const point = this.arenaPoint(Number(event.target_x) || 50, Number(event.target_y) || 50)
    const healing = event.type === "heal"
    const color = healing ? "#7bf1a8" : blocking ? "#8ce7ff" : "#ffe066"
    const count = healing ? 18 : blocking ? 24 : 36
    this.impactRings.push({
      x: point.x,
      y: point.y - 18,
      life: blocking ? 0.42 : 0.34,
      maxLife: blocking ? 0.42 : 0.34,
      color,
      blocking
    })
    if (this.impactRings.length > 12) this.impactRings.shift()

    for (let index = 0; index < count; index += 1) {
      const angle = Math.PI * 2 * index / count + Math.random() * 0.3
      const speed = 45 + Math.random() * 120
      this.particles.push({
        x: point.x, y: point.y - 18,
        vx: Math.cos(angle) * speed,
        vy: Math.sin(angle) * speed - 30,
        life: 0.55 + Math.random() * 0.35,
        maxLife: 0.9,
        size: 3 + Math.random() * 6,
        color,
        shape: healing ? "heart" : blocking ? "shard" : "spark",
        gravity: healing ? 35 : 130,
        drag: 0.985,
        angle,
        spin: (Math.random() - 0.5) * 12
      })
    }
    if (this.particles.length > 160) this.particles.splice(0, this.particles.length - 160)
  }

  startPlayerReaction(event) {
    const target = [...this.players.values()].find(player => player.data.username === event.target)
    if (!target) return

    if (event.type === "heal") {
      target.healStartedAt = performance.now()
      return
    }

    const eventX = Number(event.target_x) - Number(event.attacker_x)
    const eventY = Number(event.target_y) - Number(event.attacker_y)
    const x = Number.isFinite(eventX) ? eventX : 0
    const y = Number.isFinite(eventY) ? eventY : 1
    const magnitude = Math.hypot(x, y) || 1
    target.hitVector = {x: x / magnitude, y: y / magnitude}
    target.hitStrength = event.type === "blocked" ? 0.4 : 1
    target.hitStartedAt = performance.now()
    if (event.type === "blocked") target.blockStartedAt = performance.now()
  }

  frame(now) {
    if (document.hidden || now - this.lastPaint < 1000 / 60) {
      this.animationFrame = requestAnimationFrame(this.frame)
      return
    }

    const delta = Math.min((now - this.lastFrame) / 1000, 0.05)
    this.lastFrame = now
    this.lastPaint = now
    this.draw(now, delta)
    this.animationFrame = requestAnimationFrame(this.frame)
  }

  draw(now, delta) {
    const context = this.context
    const animationTime = this.reduceMotion ? 0 : now
    context.clearRect(0, 0, this.width, this.height)
    context.save()
    const impactAge = now - (this.impactStartedAt || -1000)
    if (!this.reduceMotion && impactAge < 220) {
      const strength = (1 - impactAge / 220) * 7 * (this.impactStrength || 1)
      context.translate((Math.random() - 0.5) * strength, (Math.random() - 0.5) * strength)
    }
    context.drawImage(this.skyLayer, 0, 0, this.width, this.height)
    this.drawClouds(context, animationTime)
    context.drawImage(this.islandLayer, 0, 0, this.width, this.height)
    this.drawMap(context)
    this.drawHud(context)

    const dragon = this.state.dragon
    if (dragon?.status === "active" || dragon?.status === "defeated") this.drawDragon(context, dragon, animationTime)

    const orderedPlayers = [...this.players.values()].sort((a, b) => a.y - b.y)
    orderedPlayers.forEach(player => {
      const smoothing = 1 - Math.exp(-20 * delta)
      player.x = lerp(player.x, player.targetX, smoothing)
      player.y = lerp(player.y, player.targetY, smoothing)
      this.drawKnight(context, player, animationTime)
    })

    this.drawProjectiles(context, delta)
    this.drawImpactRings(context, delta)
    this.drawParticles(context, delta)
    if (this.players.size === 0) this.drawWaiting(context)
    context.restore()

    if (!this.reduceMotion && impactAge < 130) {
      context.fillStyle = `rgba(255,255,255,${(1 - impactAge / 130) * 0.18})`
      context.fillRect(0, 0, this.width, this.height)
    }
  }

  drawProjectiles(context, delta) {
    this.projectiles = this.projectiles.filter(projectile => {
      projectile.elapsed += delta
      if (projectile.elapsed < projectile.delay) return true

      const progress = clamp((projectile.elapsed - projectile.delay) / projectile.duration, 0, 1)
      const start = this.arenaPoint(projectile.event.attacker_x, projectile.event.attacker_y)
      const end = this.arenaPoint(projectile.event.target_x, projectile.event.target_y)
      const settlesInGrass = projectile.event.settles_in_grass === true
      const travelProgress = settlesInGrass ? easeOutCubic(progress) : progress
      const fallProgress = settlesInGrass
        ? easeInOutCubic(clamp((progress - 0.68) / 0.32, 0, 1))
        : 0
      const x = lerp(start.x, end.x, travelProgress)
      const y = lerp(start.y, end.y, travelProgress) + BOW_GRASS_DROP_PIXELS * fallProgress
      const flightAngle = Math.atan2(end.y - start.y, end.x - start.x)
      const angle = lerpAngle(flightAngle, Math.PI / 2, fallProgress * 0.72)
      const strength = clamp(Number(projectile.event.draw_strength) || 0, 0, 1)

      context.save()
      context.translate(x, y - 12)
      context.rotate(angle)
      const holdSeconds = projectile.event.embedded
        ? BOW_EMBED_HOLD_SECONDS
        : settlesInGrass
          ? BOW_GRASS_HOLD_SECONDS
          : BOW_IMPACT_HOLD_SECONDS
      const impactAge = projectile.elapsed - projectile.delay - projectile.duration
      const fadeDuration = projectile.event.embedded || settlesInGrass
        ? 0.35
        : BOW_IMPACT_HOLD_SECONDS
      const fadeStart = Math.max(holdSeconds - fadeDuration, 0)
      const impactFade = projectile.impacted
        ? 1 - clamp((impactAge - fadeStart) / fadeDuration, 0, 1)
        : 1
      context.globalAlpha = impactFade
      if (!projectile.impacted) {
        context.shadowColor = strength >= 1 ? "rgba(255,221,82,0.98)" : "rgba(255,229,99,0.82)"
        context.shadowBlur = 8 + strength * 10
        context.strokeStyle = `rgba(255,232,121,${0.34 + strength * 0.38})`
        context.lineWidth = 5 + strength * 6
        context.beginPath(); context.moveTo(-62 - strength * 24, 0); context.lineTo(-25, 0); context.stroke()
      }
      context.shadowBlur = 0
      const arrow = this.gameImage("arrow")
      if (arrow) {
        const arrowWidth = 58 + strength * 12
        const arrowHeight = arrowWidth * arrow.naturalHeight / arrow.naturalWidth
        const arrowX = projectile.impacted && projectile.event.embedded
          ? -arrowWidth + 7
          : -arrowWidth / 2
        context.drawImage(arrow, arrowX, -arrowHeight / 2, arrowWidth, arrowHeight)
      } else {
        context.strokeStyle = "#34243d"; context.lineWidth = 7
        context.beginPath(); context.moveTo(-24, 0); context.lineTo(21, 0); context.stroke()
        context.strokeStyle = "#fff2a6"; context.lineWidth = 3
        context.beginPath(); context.moveTo(-24, 0); context.lineTo(21, 0); context.stroke()
        context.fillStyle = "#ffcf52"
        context.beginPath(); context.moveTo(31, 0); context.lineTo(18, -9); context.lineTo(18, 9); context.closePath(); context.fill()
      }
      context.restore()

      if (progress >= 1 && !projectile.impacted) {
        this.spawnImpact(projectile.event)
        projectile.impacted = true
      }
      return projectile.elapsed < projectile.delay + projectile.duration + holdSeconds
    })
  }

  drawSky(context) {
    const gradient = context.createLinearGradient(0, 0, 0, this.height)
    gradient.addColorStop(0, "#7772e8")
    gradient.addColorStop(0.55, "#a9d9f5")
    gradient.addColorStop(1, "#e7f7ef")
    context.fillStyle = gradient
    context.fillRect(0, 0, this.width, this.height)
  }

  drawClouds(context, now) {
    const drift = (now / 60) % (this.width + 240)
    for (let index = 0; index < 5; index += 1) {
      const x = (index * this.width / 4 + drift * (0.08 + index * 0.01)) % (this.width + 180) - 90
      const y = 42 + (index % 3) * 62
      context.fillStyle = "rgba(255,255,255,0.34)"
      context.beginPath()
      context.ellipse(x, y, 54, 18, 0, 0, Math.PI * 2)
      context.ellipse(x + 38, y + 2, 38, 14, 0, 0, Math.PI * 2)
      context.fill()
    }
  }

  drawIsland(context) {
    const x = Math.max(26, this.width * 0.035)
    const y = Math.max(66, this.height * 0.12)
    const width = this.width - x * 2
    const height = this.height - y - 24

    context.beginPath()
    context.moveTo(x + 25, y + 22)
    context.lineTo(x + width - 25, y + 22)
    context.quadraticCurveTo(x + width, y + 22, x + width - 5, y + 48)
    context.lineTo(x + width - 24, y + height - 10)
    context.quadraticCurveTo(x + width / 2, y + height + 28, x + 24, y + height - 10)
    context.lineTo(x + 5, y + 48)
    context.quadraticCurveTo(x, y + 22, x + 25, y + 22)
    context.fillStyle = "#7d5689"
    context.fill()

    const ground = context.createLinearGradient(0, y, 0, y + height)
    ground.addColorStop(0, "#8ee0a6")
    ground.addColorStop(1, "#4fb878")
    roundedRect(context, x, y, width, height - 28, 30, ground, "#e9ffcb", 5)

    context.save()
    context.globalAlpha = 0.13
    context.strokeStyle = "#226a55"
    context.lineWidth = 2
    for (let row = 1; row < 5; row += 1) {
      context.beginPath()
      context.moveTo(x + 22, y + row * (height - 28) / 5)
      context.lineTo(x + width - 22, y + row * (height - 28) / 5)
      context.stroke()
    }
    context.setLineDash([8, 12])
    context.beginPath()
    context.moveTo(this.width / 2, y + 20)
    context.lineTo(this.width / 2, y + height - 48)
    context.stroke()
    context.restore()

    this.drawBush(context, x + 22, y + 30, "#4da766")
    this.drawBush(context, x + width - 24, y + height - 64, "#3e9d63")
  }

  drawMap(context) {
    if (this.state.map?.id === "river_bridge") {
      this.drawRiverBridge(context)
    } else {
      this.drawOpenFieldWalls(context)
    }
  }

  drawOpenFieldWalls(context) {
    const walls = (this.state.map?.obstacles || []).filter(obstacle => obstacle.kind === "stone_wall")
    walls.forEach((wall, wallIndex) => {
      const rect = this.arenaRect(wall)
      context.save()
      context.fillStyle = "rgba(32,36,58,0.24)"
      context.beginPath()
      context.ellipse(
        rect.x + rect.width / 2 + 5,
        rect.y + rect.height + 8,
        rect.width * 0.62,
        Math.max(6, rect.height * 0.24),
        0,
        0,
        Math.PI * 2
      )
      context.fill()

      const wallGradient = context.createLinearGradient(rect.x, rect.y, rect.x, rect.y + rect.height)
      wallGradient.addColorStop(0, "#d9e1df")
      wallGradient.addColorStop(0.45, "#9ba9ad")
      wallGradient.addColorStop(1, "#64757f")
      roundedRect(context, rect.x, rect.y, rect.width, rect.height, 7, wallGradient, "#435363", 3)

      context.strokeStyle = "rgba(55,70,82,0.62)"
      context.lineWidth = 1.5
      const rows = Math.max(2, Math.round(rect.height / 15))
      for (let row = 1; row < rows; row += 1) {
        const stoneY = rect.y + rect.height * row / rows
        context.beginPath(); context.moveTo(rect.x + 2, stoneY); context.lineTo(rect.x + rect.width - 2, stoneY); context.stroke()
      }
      const columns = Math.max(2, Math.round(rect.width / 22))
      for (let column = 1; column < columns; column += 1) {
        const stoneX = rect.x + rect.width * column / columns
        const offset = wallIndex % 2 === 0 ? 0 : rect.height / rows / 2
        for (let row = 0; row < rows; row += 1) {
          const top = rect.y + row * rect.height / rows + offset
          context.beginPath()
          context.moveTo(stoneX, Math.max(rect.y + 2, top))
          context.lineTo(stoneX, Math.min(rect.y + rect.height - 2, top + rect.height / rows * 0.55))
          context.stroke()
        }
      }
      context.strokeStyle = "rgba(255,255,255,0.58)"
      context.lineWidth = 2
      context.beginPath(); context.moveTo(rect.x + 7, rect.y + 5); context.lineTo(rect.x + rect.width - 7, rect.y + 5); context.stroke()
      context.restore()
    })
  }

  drawRiverBridge(context) {
    const river = this.arenaRect({x: 44, y: 8, width: 12, height: 84})
    const bridge = this.arenaRect(this.state.map?.bridge || {x: 44, y: 42, width: 12, height: 16})

    const water = context.createLinearGradient(river.x, 0, river.x + river.width, 0)
    water.addColorStop(0, "#3194c7")
    water.addColorStop(0.5, "#6bd5e8")
    water.addColorStop(1, "#277fb7")
    context.fillStyle = water
    context.fillRect(river.x, river.y, river.width, river.height)

    context.strokeStyle = "rgba(224,255,255,0.58)"
    context.lineWidth = 3
    for (let wave = 0; wave < 8; wave += 1) {
      const waveY = river.y + 16 + wave * (river.height - 24) / 8
      context.beginPath()
      context.moveTo(river.x + 5, waveY)
      context.bezierCurveTo(
        river.x + river.width * 0.3,
        waveY - 5,
        river.x + river.width * 0.7,
        waveY + 5,
        river.x + river.width - 5,
        waveY
      )
      context.stroke()
    }

    context.fillStyle = "#426b58"
    context.fillRect(river.x - 5, river.y, 5, river.height)
    context.fillRect(river.x + river.width, river.y, 5, river.height)

    const bridgeX = bridge.x - 12
    const bridgeWidth = bridge.width + 24
    context.fillStyle = "rgba(37,31,45,0.28)"
    roundedRect(context, bridgeX + 4, bridge.y + 7, bridgeWidth, bridge.height, 5, context.fillStyle)
    roundedRect(context, bridgeX, bridge.y, bridgeWidth, bridge.height, 5, "#9a633e", "#5e3b32", 4)

    const plankCount = 7
    context.strokeStyle = "#603d32"
    context.lineWidth = 2
    for (let plank = 1; plank < plankCount; plank += 1) {
      const plankX = bridgeX + bridgeWidth * plank / plankCount
      context.beginPath(); context.moveTo(plankX, bridge.y + 2); context.lineTo(plankX, bridge.y + bridge.height - 2); context.stroke()
    }
    context.strokeStyle = "#e4b66d"
    context.lineWidth = 3
    context.beginPath(); context.moveTo(bridgeX + 3, bridge.y + 5); context.lineTo(bridgeX + bridgeWidth - 3, bridge.y + 5); context.stroke()
    context.beginPath(); context.moveTo(bridgeX + 3, bridge.y + bridge.height - 5); context.lineTo(bridgeX + bridgeWidth - 3, bridge.y + bridge.height - 5); context.stroke()
  }

  drawBush(context, x, y, color) {
    context.fillStyle = color
    ;[[-9, 3, 13], [5, 1, 16], [15, 7, 11]].forEach(([dx, dy, radius]) => {
      context.beginPath(); context.arc(x + dx, y + dy, radius, 0, Math.PI * 2); context.fill()
    })
    context.fillStyle = "rgba(255,255,255,0.18)"
    context.beginPath(); context.arc(x, y - 4, 5, 0, Math.PI * 2); context.fill()
  }

  drawRock(context, x, y) {
    context.fillStyle = "rgba(34,74,89,0.16)"
    context.beginPath(); context.ellipse(x, y + 8, 18, 8, 0, 0, Math.PI * 2); context.fill()
    roundedRect(context, x - 13, y - 8, 26, 19, 9, "#9eafad", "#d9e5db", 2)
  }

  drawHud(context) {
    this.drawTeamBadge(context, 20, 17, "red", this.aliveCounts.red)
    this.drawTeamBadge(context, this.width - 168, 17, "blue", this.aliveCounts.blue)

    roundedRect(context, this.width / 2 - 76, 16, 152, 38, 19, "rgba(39,29,83,0.88)", "rgba(255,255,255,0.45)", 2)
    context.fillStyle = "#fff7df"
    context.font = "800 11px ui-rounded, system-ui, sans-serif"
    context.textAlign = "center"
    context.textBaseline = "middle"
    context.fillText("RECENTLY KNIGHTED", this.width / 2, 29)
    context.fillStyle = "#ffd66b"
    context.font = "900 8px ui-rounded, system-ui, sans-serif"
    context.fillText((this.state.map?.name || "Open Field").toUpperCase(), this.width / 2, 42)
  }

  drawTeamBadge(context, x, y, team, alive) {
    const palette = TEAM[team]
    const players = [...this.players.values()].filter(player => player.data.team === team)
    const visiblePlayers = players.slice(0, 3)

    roundedRect(context, x, y, 148, 38, 19, "rgba(255,255,255,0.9)", palette.light, 2)
    if (visiblePlayers.length) {
      visiblePlayers.forEach((player, index) => {
        this.drawTeamBadgeAvatar(context, player, x + 18 + index * 14, y + 19, palette)
      })
    } else {
      context.fillStyle = palette.main
      context.beginPath(); context.arc(x + 20, y + 19, 10, 0, Math.PI * 2); context.fill()
    }

    const labelX = x + Math.max(38, 25 + visiblePlayers.length * 14)
    context.fillStyle = palette.ink
    context.font = "800 11px ui-rounded, system-ui, sans-serif"
    context.textAlign = "left"; context.textBaseline = "middle"
    context.fillText(`${team.toUpperCase()} · ${alive} UP`, labelX, y + 19)
  }

  drawTeamBadgeAvatar(context, player, x, y, palette) {
    const data = player.data
    const image = this.images.get(data.avatar)

    context.save()
    context.globalAlpha = data.health > 0 ? 1 : 0.45
    context.beginPath()
    context.arc(x, y, 10, 0, Math.PI * 2)
    context.fillStyle = "#fff7df"
    context.fill()
    context.clip()

    if (image?.complete && image.naturalWidth) {
      context.drawImage(image, x - 11, y - 11, 22, 22)
    } else {
      context.fillStyle = palette.ink
      context.font = "900 10px system-ui, sans-serif"
      context.textAlign = "center"
      context.textBaseline = "middle"
      context.fillText((data.username || "?").slice(0, 1).toUpperCase(), x, y)
    }
    context.restore()

    context.beginPath()
    context.arc(x, y, 10, 0, Math.PI * 2)
    context.strokeStyle = "rgba(255,255,255,0.95)"
    context.lineWidth = 2
    context.stroke()
  }

  drawKnight(context, player, now) {
    const data = player.data
    const point = this.arenaPoint(player.x, player.y)
    const palette = TEAM[data.team] || TEAM.blue
    const defeatAge = this.reduceMotion || !player.defeatedStartedAt ? Infinity : now - player.defeatedStartedAt
    const defeatProgress = data.health <= 0 ? clamp(defeatAge / 620, 0, 1) : 0
    const defeated = data.health <= 0 && defeatAge >= 0
    const movementDistance = Math.hypot(player.x - player.targetX, player.y - player.targetY)
    const walking = movementDistance > 0.12
    const stride = walking ? Math.sin(now / 72 + player.phase) : 0
    const bob = defeated ? 0 : walking ? Math.abs(stride) * -3.5 : Math.sin(now / 250 + player.phase) * 1.25
    const scale = clamp(this.width / 900, 0.72, 1.15)
    const attackAge = this.reduceMotion || !player.attackStartedAt ? Infinity : now - player.attackStartedAt
    const attacking = attackAge >= 0 && attackAge < 460
    const attackProgress = attacking ? attackAge / 460 : 1
    const bowDrawAge = this.reduceMotion || !player.bowDrawStartedAt ? 0 : now - player.bowDrawStartedAt
    const bowStrength = bowDrawStrength(bowDrawAge)
    const bowCharging = data.weapon === "bow" && player.bowDrawStartedAt !== null
    const bowReleaseAge = this.reduceMotion || !player.bowReleasedAt ? Infinity : now - player.bowReleasedAt
    const bowReleaseProgress = clamp(bowReleaseAge / 240, 0, 1)
    const hitAge = this.reduceMotion || !player.hitStartedAt ? Infinity : now - player.hitStartedAt
    const hitProgress = clamp(hitAge / 360, 0, 1)
    const recoil = hitAge < 360
      ? Math.sin(hitProgress * Math.PI) * (1 - hitProgress) * 22 * (player.hitStrength || 1)
      : 0
    const facingX = Number(data.facing_x ?? (data.team === "red" ? 1 : -1))
    const facingY = Number(data.facing_y ?? 0)
    const lunge = bowCharging
      ? -5 * easeInOutCubic(bowStrength)
      : this.attackLunge(data.weapon, attackProgress, attacking)
    const swapAge = this.reduceMotion || !player.swapStartedAt ? Infinity : now - player.swapStartedAt
    const swapTilt = swapAge < 340 ? Math.sin(swapAge / 340 * Math.PI * 2) * 0.09 : 0
    const swapPop = swapAge < 340 ? lerp(0.82, 1, easeOutBack(clamp(swapAge / 340, 0, 1))) : 1
    const actionShape = bowCharging
      ? {
          forward: lerp(1, 0.91, easeInOutCubic(bowStrength)),
          side: lerp(1, 1.06, easeInOutCubic(bowStrength))
        }
      : this.attackShape(data.weapon, attackProgress, attacking)

    if (walking && !defeated && !this.reduceMotion) this.spawnFootDust(player, point, palette, now)

    context.save()
    context.translate(
      point.x + facingX * lunge + player.hitVector.x * recoil,
      point.y + facingY * lunge + player.hitVector.y * recoil + bob
    )
    context.globalAlpha = defeated ? lerp(1, 0.45, defeatProgress) : 1

    const facingAngle = Math.atan2(facingY, facingX)
    context.rotate(facingAngle)
    context.scale(actionShape.forward * swapPop, actionShape.side * swapPop)
    context.rotate(-facingAngle)

    context.fillStyle = "rgba(30,38,70,0.22)"
    context.beginPath(); context.ellipse(0, 23, 31 * scale, 10 * scale, 0, 0, Math.PI * 2); context.fill()

    if (defeated) context.rotate(-Math.PI / 2.7 * easeOutCubic(defeatProgress))
    else context.rotate(swapTilt + stride * 0.035 * facingX)

    this.drawFacingGroundCue(context, palette, scale, facingX, facingY)
    this.drawKnightActionAura(context, player, palette, scale, now)
    this.drawCapeAndBoots(context, palette, scale, facingX, facingY, stride, walking)

    const squash = walking ? Math.abs(stride) * 0.035 : 0
    context.scale(1 + squash, 1 - squash)
    context.fillStyle = palette.dark
    context.beginPath(); context.ellipse(0, 5, 28 * scale, 31 * scale, 0, 0, Math.PI * 2); context.fill()
    context.fillStyle = palette.main
    context.beginPath(); context.ellipse(0, -1, 26 * scale, 29 * scale, 0, 0, Math.PI * 2); context.fill()

    const image = this.images.get(data.avatar)
    const generatedHelmet = this.drawKnightHelmet(context, data, palette, scale, image, facingX, facingY)
    if (!generatedHelmet) this.drawDirectionalVisor(context, palette, scale, facingX, facingY)

    if (hitAge < 180) {
      context.save()
      context.globalAlpha = (1 - hitAge / 180) * 0.55
      context.fillStyle = "#ffffff"
      context.beginPath(); context.ellipse(0, -3 * scale, 28 * scale, 34 * scale, 0, 0, Math.PI * 2); context.fill()
      context.restore()
    }

    if (!defeated) {
      this.drawBowAimGuide(context, player, palette, scale, now)
      this.drawWeapon(
        context,
        data,
        palette,
        scale,
        attackProgress,
        attacking,
        bowStrength,
        bowReleaseProgress,
        now
      )
    }
    if (data.blocking && !defeated) this.drawShield(context, data, palette, scale, now)
    if (!defeated) this.drawBowChargeMeter(context, player, palette, scale, now)
    context.restore()

    this.drawPlayerLabel(context, point, player, palette, scale)
  }

  attackLunge(weapon, progress, attacking) {
    if (!attacking) return 0
    if (weapon === "bow") {
      if (progress < 0.58) return -5 * easeInOutCubic(progress / 0.58)
      return 9 * (1 - easeOutCubic((progress - 0.58) / 0.42))
    }
    if (progress < 0.24) return -4 * easeInOutCubic(progress / 0.24)
    if (progress < 0.58) return lerp(-4, 22, easeOutCubic((progress - 0.24) / 0.34))
    return 22 * (1 - easeInOutCubic((progress - 0.58) / 0.42))
  }

  attackShape(weapon, progress, attacking) {
    if (!attacking) return {forward: 1, side: 1}
    if (weapon === "bow") {
      if (progress < 0.58) {
        const tension = easeInOutCubic(progress / 0.58)
        return {forward: lerp(1, 0.91, tension), side: lerp(1, 1.06, tension)}
      }
      const release = 1 - easeOutCubic((progress - 0.58) / 0.42)
      return {forward: 1 + release * 0.14, side: 1 - release * 0.08}
    }
    if (progress < 0.24) {
      const windup = easeInOutCubic(progress / 0.24)
      return {forward: lerp(1, 0.9, windup), side: lerp(1, 1.08, windup)}
    }
    const strike = Math.sin(clamp((progress - 0.24) / 0.76, 0, 1) * Math.PI)
    return {forward: 1 + strike * 0.16, side: 1 - strike * 0.09}
  }

  spawnFootDust(player, point, palette, now) {
    if (now - player.lastDustAt < 145) return
    player.lastDustAt = now
    for (const offset of [-1, 1]) {
      this.particles.push({
        x: point.x + offset * (8 + Math.random() * 5),
        y: point.y + 22,
        vx: offset * (8 + Math.random() * 14),
        vy: -8 - Math.random() * 14,
        life: 0.28 + Math.random() * 0.12,
        maxLife: 0.4,
        size: 4 + Math.random() * 4,
        color: palette.light,
        shape: "dust",
        gravity: -8,
        drag: 0.92,
        angle: 0,
        spin: 0
      })
    }
    if (this.particles.length > 160) this.particles.splice(0, this.particles.length - 160)
  }

  drawFacingGroundCue(context, palette, scale, facingX, facingY) {
    context.save()
    context.rotate(Math.atan2(facingY, facingX))
    context.globalAlpha = 0.72
    context.fillStyle = palette.light
    context.strokeStyle = palette.ink
    context.lineWidth = 2.5 * scale
    context.beginPath()
    context.moveTo(10 * scale, 13 * scale)
    context.lineTo(58 * scale, 23 * scale)
    context.lineTo(10 * scale, 33 * scale)
    context.quadraticCurveTo(25 * scale, 23 * scale, 10 * scale, 13 * scale)
    context.fill()
    context.stroke()
    context.globalAlpha = 0.95
    context.fillStyle = palette.main
    context.beginPath()
    context.moveTo(26 * scale, 18 * scale)
    context.lineTo(48 * scale, 23 * scale)
    context.lineTo(26 * scale, 28 * scale)
    context.closePath()
    context.fill()
    context.restore()
  }

  drawDirectionalVisor(context, palette, scale, facingX, facingY) {
    context.save()
    context.translate(0, -14 * scale)
    context.rotate(Math.atan2(facingY, facingX))
    context.fillStyle = palette.light
    context.strokeStyle = "#46576c"
    context.lineWidth = 2.5 * scale
    context.beginPath()
    context.moveTo(10 * scale, -9 * scale)
    context.lineTo(40 * scale, 0)
    context.lineTo(10 * scale, 9 * scale)
    context.closePath()
    context.fill()
    context.stroke()
    context.fillStyle = palette.main
    context.beginPath()
    context.moveTo(17 * scale, -4 * scale)
    context.lineTo(32 * scale, 0)
    context.lineTo(17 * scale, 4 * scale)
    context.closePath()
    context.fill()
    context.restore()
  }

  drawCapeAndBoots(context, palette, scale, facingX, facingY, stride, walking) {
    const angle = Math.atan2(facingY, facingX)
    context.save()
    context.rotate(angle)
    context.fillStyle = palette.ink
    context.beginPath()
    context.moveTo(-16 * scale, -14 * scale)
    context.quadraticCurveTo((-35 - Math.abs(stride) * 4) * scale, -5 * scale, -27 * scale, 18 * scale)
    context.quadraticCurveTo(-14 * scale, 13 * scale, -10 * scale, 3 * scale)
    context.closePath()
    context.fill()
    context.restore()

    context.fillStyle = "#3b354f"
    const footOffset = walking ? stride * 5 * scale : 0
    roundedRect(context, -19 * scale + footOffset, 17 * scale, 14 * scale, 9 * scale, 4 * scale, "#3b354f")
    roundedRect(context, 5 * scale - footOffset, 17 * scale, 14 * scale, 9 * scale, 4 * scale, "#3b354f")
  }

  drawKnightActionAura(context, player, palette, scale, now) {
    const healAge = this.reduceMotion || !player.healStartedAt ? Infinity : now - player.healStartedAt
    if (healAge < 700) {
      const progress = healAge / 700
      context.save()
      context.globalAlpha = (1 - progress) * 0.8
      context.strokeStyle = "#8dffc2"
      context.lineWidth = 4 * scale
      context.beginPath()
      context.ellipse(0, 6 * scale, (20 + progress * 24) * scale, (8 + progress * 9) * scale, 0, 0, Math.PI * 2)
      context.stroke()
      context.restore()
    }

    const blockAge = this.reduceMotion || !player.blockStartedAt ? Infinity : now - player.blockStartedAt
    if (blockAge < 260) {
      const progress = blockAge / 260
      context.save()
      context.globalAlpha = 1 - progress
      context.strokeStyle = palette.light
      context.lineWidth = 5 * scale
      context.beginPath(); context.arc(0, 0, (30 + progress * 15) * scale, 0, Math.PI * 2); context.stroke()
      context.restore()
    }

    const swapAge = this.reduceMotion || !player.swapStartedAt ? Infinity : now - player.swapStartedAt
    if (swapAge < 340) {
      const progress = swapAge / 340
      context.save()
      context.rotate(progress * Math.PI * 1.5)
      context.globalAlpha = Math.sin(progress * Math.PI)
      context.strokeStyle = "#fff0a6"
      context.lineWidth = 3 * scale
      context.setLineDash([5 * scale, 8 * scale])
      context.beginPath(); context.arc(0, -7 * scale, 34 * scale, 0, Math.PI * 2); context.stroke()
      context.setLineDash([])
      context.fillStyle = palette.light
      for (const angle of [0, Math.PI / 2, Math.PI, Math.PI * 1.5]) {
        context.beginPath()
        context.arc(Math.cos(angle) * 34 * scale, -7 * scale + Math.sin(angle) * 34 * scale, 3 * scale, 0, Math.PI * 2)
        context.fill()
      }
      context.restore()
    }
  }

  drawBowChargeMeter(context, player, palette, scale, now) {
    if (player.data.weapon !== "bow" || player.bowDrawStartedAt === null) return
    const drawAge = this.reduceMotion ? BOW_FULL_DRAW_MS : now - player.bowDrawStartedAt
    const strength = bowDrawStrength(drawAge)
    const startAngle = -Math.PI / 2
    const endAngle = startAngle + Math.PI * 2 * strength
    const radius = 40 * scale
    const pulse = strength >= 1 ? 0.8 + Math.sin(now / 75) * 0.18 : 1

    context.save()
    context.globalAlpha = 0.68
    context.strokeStyle = "#2d2454"
    context.lineWidth = 8 * scale
    context.beginPath(); context.arc(0, -7 * scale, radius, 0, Math.PI * 2); context.stroke()
    context.globalAlpha = pulse
    context.strokeStyle = strength >= 1 ? "#ffd45c" : palette.light
    context.lineWidth = 6 * scale
    context.lineCap = "round"
    context.beginPath(); context.arc(0, -7 * scale, radius, startAngle, endAngle); context.stroke()

    context.globalAlpha = 0.9
    context.strokeStyle = "rgba(255,255,255,0.82)"
    context.lineWidth = 2 * scale
    for (const tickStrength of [0.5, 1]) {
      const tickAngle = startAngle + Math.PI * 2 * tickStrength
      context.beginPath()
      context.moveTo(
        Math.cos(tickAngle) * (radius - 5 * scale),
        -7 * scale + Math.sin(tickAngle) * (radius - 5 * scale)
      )
      context.lineTo(
        Math.cos(tickAngle) * (radius + 5 * scale),
        -7 * scale + Math.sin(tickAngle) * (radius + 5 * scale)
      )
      context.stroke()
    }

    if (strength > 0) {
      context.fillStyle = strength >= 1 ? "#fff4b8" : "#ffffff"
      context.shadowColor = context.fillStyle
      context.shadowBlur = 8 * scale
      context.beginPath()
      context.arc(
        Math.cos(endAngle) * radius,
        -7 * scale + Math.sin(endAngle) * radius,
        4 * scale,
        0,
        Math.PI * 2
      )
      context.fill()
    }
    context.restore()
  }

  drawBowAimGuide(context, player, palette, scale, now) {
    if (player.data.weapon !== "bow" || player.bowDrawStartedAt === null) return

    const data = player.data
    const facingX = Number(data.facing_x ?? (data.team === "red" ? 1 : -1))
    const facingY = Number(data.facing_y ?? 0)
    const drawAge = this.reduceMotion ? BOW_FULL_DRAW_MS : now - player.bowDrawStartedAt
    const strength = bowDrawStrength(drawAge)
    const range = lerp(SWORD_RANGE, 66, strength)
    const length = this.rangePixels(range, facingX, facingY)
    const pulse = strength >= 1 ? 0.76 + Math.sin(now / 70) * 0.2 : 0.72
    const start = 43 * scale

    context.save()
    this.orientToFacing(context, facingX, facingY)
    context.globalAlpha = pulse
    context.strokeStyle = strength >= 1 ? "#ffd45c" : palette.light
    context.lineWidth = (2.5 + strength * 2) * scale
    context.lineCap = "round"
    context.setLineDash([7 * scale, 9 * scale])
    context.lineDashOffset = -now / 35
    context.beginPath()
    context.moveTo(start, -2 * scale)
    context.lineTo(Math.max(start, length), -2 * scale)
    context.stroke()
    context.setLineDash([])

    const tip = Math.max(start + 5 * scale, length)
    context.fillStyle = strength >= 1 ? "#fff1a6" : palette.light
    context.shadowColor = context.fillStyle
    context.shadowBlur = (5 + strength * 8) * scale
    context.beginPath()
    context.moveTo(tip + 7 * scale, -2 * scale)
    context.lineTo(tip - 4 * scale, -9 * scale)
    context.lineTo(tip - 4 * scale, 5 * scale)
    context.closePath()
    context.fill()
    context.restore()
  }

  drawKnightHelmet(context, data, palette, scale, image, facingX, facingY) {
    const armor = this.gameImage("armor")
    if (armor) {
      context.save()
      context.beginPath()
      context.arc(0, -14 * scale, 19 * scale, 0, Math.PI * 2)
      context.clip()
      if (image?.complete && image.naturalWidth) {
        context.drawImage(image, -21 * scale, -35 * scale, 42 * scale, 42 * scale)
      } else {
        context.fillStyle = "#fff7df"
        context.fillRect(-20 * scale, -34 * scale, 40 * scale, 40 * scale)
        context.fillStyle = palette.ink
        context.font = `900 ${16 * scale}px system-ui`
        context.textAlign = "center"
        context.textBaseline = "middle"
        context.fillText((data.username || "?").slice(0, 1).toUpperCase(), 0, -14 * scale)
      }
      context.restore()

      context.save()
      this.orientToFacing(context, facingX, facingY)
      context.drawImage(armor, -53 * scale, -67 * scale, 96 * scale, 94 * scale)
      context.restore()
      return true
    }

    context.save()

    // Team-colored horsehair crest keeps teams readable even when knights overlap.
    context.fillStyle = palette.dark
    context.beginPath()
    context.moveTo(-7 * scale, -38 * scale)
    context.quadraticCurveTo(-2 * scale, -56 * scale, 9 * scale, -51 * scale)
    context.quadraticCurveTo(17 * scale, -47 * scale, 10 * scale, -38 * scale)
    context.closePath()
    context.fill()
    context.fillStyle = palette.main
    context.beginPath()
    context.moveTo(-2 * scale, -39 * scale)
    context.quadraticCurveTo(2 * scale, -52 * scale, 9 * scale, -48 * scale)
    context.quadraticCurveTo(13 * scale, -44 * scale, 7 * scale, -38 * scale)
    context.closePath()
    context.fill()

    const steel = "#c8d5df"
    context.fillStyle = steel
    context.beginPath()
    context.ellipse(0, -14 * scale, 27 * scale, 29 * scale, 0, 0, Math.PI * 2)
    context.fill()
    context.strokeStyle = "#46576c"
    context.lineWidth = 2.5 * scale
    context.stroke()
    context.strokeStyle = "rgba(255,255,255,0.75)"
    context.lineWidth = 2 * scale
    context.beginPath(); context.arc(-2 * scale, -15 * scale, 22 * scale, 3.65, 5.1); context.stroke()

    // The avatar is the knight's face, inset behind the helmet opening.
    context.save()
    context.beginPath()
    context.roundRect(-18 * scale, -30 * scale, 36 * scale, 35 * scale, 11 * scale)
    context.clip()
    if (image?.complete && image.naturalWidth) {
      context.drawImage(image, -21 * scale, -34 * scale, 42 * scale, 42 * scale)
    } else {
      context.fillStyle = "#fff7df"
      context.fillRect(-19 * scale, -31 * scale, 38 * scale, 37 * scale)
      context.fillStyle = palette.ink
      context.font = `900 ${16 * scale}px system-ui`
      context.textAlign = "center"
      context.textBaseline = "middle"
      context.fillText((data.username || "?").slice(0, 1).toUpperCase(), 0, -12 * scale)
    }
    context.restore()

    // Brow and cheek guards frame the avatar without obscuring its face.
    context.fillStyle = steel
    roundedRect(context, -21 * scale, -31 * scale, 42 * scale, 8 * scale, 4 * scale, steel, "#46576c", 1.5 * scale)

    context.beginPath()
    context.moveTo(-25 * scale, -24 * scale)
    context.lineTo(-18 * scale, -20 * scale)
    context.lineTo(-14 * scale, 6 * scale)
    context.lineTo(-23 * scale, 10 * scale)
    context.quadraticCurveTo(-29 * scale, -4 * scale, -25 * scale, -24 * scale)
    context.closePath()
    context.fill()
    context.stroke()

    context.beginPath()
    context.moveTo(25 * scale, -24 * scale)
    context.lineTo(18 * scale, -20 * scale)
    context.lineTo(14 * scale, 6 * scale)
    context.lineTo(23 * scale, 10 * scale)
    context.quadraticCurveTo(29 * scale, -4 * scale, 25 * scale, -24 * scale)
    context.closePath()
    context.fill()
    context.stroke()

    context.fillStyle = palette.main
    for (const x of [-20, 20]) {
      context.beginPath()
      context.arc(x * scale, -26 * scale, 2.5 * scale, 0, Math.PI * 2)
      context.fill()
    }

    context.restore()
    return false
  }

  drawWeapon(
    context,
    data,
    palette,
    scale,
    attackProgress,
    attacking,
    bowDrawStrength,
    bowReleaseProgress,
    now
  ) {
    const facingX = Number(data.facing_x ?? (data.team === "red" ? 1 : -1))
    const facingY = Number(data.facing_y ?? 0)
    const facingAngle = Math.atan2(facingY, facingX)
    const swordReach = this.swordReachPixels(facingX, facingY)
    context.save()
    context.strokeStyle = palette.ink; context.lineWidth = 4 * scale; context.lineCap = "round"
    if (data.weapon === "bow") {
      this.orientToFacing(context, facingX, facingY)
      context.translate(17 * scale, -2 * scale)
      const releasedTension = bowReleaseProgress < 1 ? 1 - easeOutCubic(bowReleaseProgress) : 0
      const drawProgress = Math.max(easeInOutCubic(bowDrawStrength), releasedTension)
      const stringPull = drawProgress * 15 * scale
      const tremble = bowDrawStrength >= 1 && !this.reduceMotion ? Math.sin(now / 28) * 1.3 * scale : 0

      const bow = this.gameImage("bow")
      if (bow) {
        context.save()
        context.translate(-drawProgress * 4 * scale, tremble)
        context.scale(1 - drawProgress * 0.08, 1 + drawProgress * 0.08)
        context.drawImage(bow, -24 * scale, -24 * scale, 72 * scale, 51 * scale)
        context.strokeStyle = bowDrawStrength >= 1 ? "#fff4b8" : "rgba(255,247,223,0.92)"
        context.lineWidth = (1.4 + drawProgress * 0.7) * scale
        context.beginPath()
        context.moveTo(10 * scale, -17 * scale)
        context.lineTo(10 * scale - stringPull, 0)
        context.lineTo(10 * scale, 17 * scale)
        context.stroke()

        if (bowDrawStrength > 0 || releasedTension > 0) {
          const loadedArrow = this.gameImage("arrow")
          if (loadedArrow) {
            const arrowWidth = 42 * scale
            const arrowHeight = arrowWidth * loadedArrow.naturalHeight / loadedArrow.naturalWidth
            context.drawImage(
              loadedArrow,
              -19 * scale - stringPull,
              -arrowHeight / 2,
              arrowWidth,
              arrowHeight
            )
          }
        }
        context.restore()
      } else {
        context.beginPath(); context.arc(5 * scale, 0, 14 * scale, -Math.PI / 2, Math.PI / 2); context.stroke()
        context.strokeStyle = "#fff7df"; context.lineWidth = 1.5 * scale
        context.beginPath()
        context.moveTo(5 * scale, -14 * scale)
        context.lineTo(5 * scale - stringPull, 0)
        context.lineTo(5 * scale, 14 * scale)
        context.stroke()

        if (!attacking || attackProgress < 0.58) {
          const arrowStart = 5 * scale - stringPull
          context.strokeStyle = "#5c354a"
          context.lineWidth = 2.5 * scale
          context.beginPath(); context.moveTo(arrowStart - 15 * scale, 0); context.lineTo(arrowStart + 12 * scale, 0); context.stroke()
          context.fillStyle = "#fff3b0"
          context.beginPath()
          context.moveTo(arrowStart + 17 * scale, 0)
          context.lineTo(arrowStart + 9 * scale, -5 * scale)
          context.lineTo(arrowStart + 9 * scale, 5 * scale)
          context.closePath(); context.fill()
        }
      }
    } else {
      const idleAngle = uprightPerpendicularAngle(facingAngle)
      const swingStart = facingAngle + SWORD_SWING_START
      const swingEnd = facingAngle + SWORD_SWING_END
      let swordAngle = idleAngle
      if (attacking && attackProgress < 0.24) {
        swordAngle = lerpAngle(
          idleAngle,
          swingStart,
          easeInOutCubic(attackProgress / 0.24)
        )
      } else if (attacking && attackProgress < 0.62) {
        swordAngle = lerpAngle(
          swingStart,
          swingEnd,
          easeOutCubic((attackProgress - 0.24) / 0.38)
        )
      } else if (attacking) {
        swordAngle = lerpAngle(
          swingEnd,
          idleAngle,
          easeInOutCubic((attackProgress - 0.62) / 0.38)
        )
      }
      context.translate(facingX * 18 * scale, facingY * 18 * scale - 1 * scale)
      context.rotate(swordAngle)
      const hiltOffset = 17 * scale
      const bladeLength = Math.max(28 * scale, swordReach - hiltOffset)
      const bladeWidth = 6 * scale
      const sword = this.gameImage("sword")
      if (sword) {
        const swordWidth = bladeLength + 17 * scale
        const swordHeight = swordWidth * sword.naturalHeight / sword.naturalWidth
        context.drawImage(sword, -13 * scale, -swordHeight / 2, swordWidth, swordHeight)
      } else {
        context.fillStyle = "#dcedf5"
        context.strokeStyle = "#51677c"
        context.lineWidth = 2 * scale
        context.beginPath()
        context.moveTo(2 * scale, -bladeWidth)
        context.lineTo(bladeLength - 9 * scale, -bladeWidth)
        context.lineTo(bladeLength, 0)
        context.lineTo(bladeLength - 9 * scale, bladeWidth)
        context.lineTo(2 * scale, bladeWidth)
        context.closePath()
        context.fill()
        context.stroke()
        context.strokeStyle = "rgba(255,255,255,0.9)"
        context.lineWidth = 2 * scale
        context.beginPath(); context.moveTo(5 * scale, -2 * scale); context.lineTo(bladeLength - 8 * scale, -2 * scale); context.stroke()
        context.strokeStyle = "#6f4a5c"; context.lineWidth = 6 * scale
        context.beginPath(); context.moveTo(-9 * scale, 0); context.lineTo(4 * scale, 0); context.stroke()
        context.lineWidth = 5 * scale
        context.beginPath(); context.moveTo(3 * scale, -10 * scale); context.lineTo(3 * scale, 10 * scale); context.stroke()
      }
    }
    context.restore()

    if (attacking && data.weapon !== "bow" && attackProgress >= 0.2 && attackProgress <= 0.7) {
      context.save()
      context.rotate(facingAngle)
      const slashProgress = clamp((attackProgress - 0.2) / 0.5, 0, 1)
      context.strokeStyle = `rgba(255,248,196,${Math.sin(slashProgress * Math.PI) * 0.9})`
      context.lineWidth = 8 * scale
      context.lineCap = "round"
      context.beginPath()
      context.arc(
        0,
        0,
        swordReach * 0.94,
        SWORD_SWING_START,
        SWORD_SWING_START + slashProgress * (SWORD_SWING_END - SWORD_SWING_START)
      )
      context.stroke()
      context.strokeStyle = `rgba(255,255,255,${Math.sin(slashProgress * Math.PI) * 0.8})`
      context.lineWidth = 3 * scale
      context.stroke()
      context.restore()
    }
  }

  drawShield(context, data, palette, scale, now) {
    const facingX = Number(data.facing_x ?? (data.team === "red" ? 1 : -1))
    const facingY = Number(data.facing_y ?? 0)
    context.save()
    this.orientToFacing(context, facingX, facingY)
    context.translate(27 * scale, 0)
    context.rotate(Math.sin(now / 140) * 0.04)
    const shield = this.gameImage("shield")
    if (shield) {
      context.drawImage(shield, -20 * scale, -27 * scale, 52 * scale, 54 * scale)
      context.restore()
      return
    }
    context.beginPath()
    context.moveTo(0, -14 * scale); context.quadraticCurveTo(-19 * scale, -10 * scale, -14 * scale, 7 * scale)
    context.quadraticCurveTo(-8 * scale, 20 * scale, 0, 23 * scale)
    context.quadraticCurveTo(8 * scale, 20 * scale, 14 * scale, 7 * scale)
    context.quadraticCurveTo(19 * scale, -10 * scale, 0, -14 * scale)
    context.fillStyle = palette.light; context.fill()
    context.strokeStyle = "#fff7df"; context.lineWidth = 3 * scale; context.stroke()
    context.strokeStyle = palette.ink
    context.lineWidth = 4 * scale
    context.lineCap = "round"
    context.beginPath()
    context.moveTo(-7 * scale, -7 * scale)
    context.lineTo(7 * scale, 0)
    context.lineTo(-7 * scale, 7 * scale)
    context.stroke()
    context.fillStyle = palette.main
    context.beginPath(); context.arc(0, 0, 4 * scale, 0, Math.PI * 2); context.fill()
    context.restore()
  }

  drawPlayerLabel(context, point, player, palette, scale) {
    const data = player.data
    context.font = "800 11px ui-rounded, system-ui, sans-serif"
    player.labelWidth ||= clamp(context.measureText(data.username || "Knight").width + 34, 90, 150)
    const width = player.labelWidth
    const x = point.x - width / 2
    const y = point.y + 35 * scale
    const meterWidth = Math.min(width - 28, 68)
    const meterX = point.x - meterWidth / 2
    const healthY = y + 19
    const healChargeY = y + 25
    const healCharge = healingCharge(data.last_heal_at)

    roundedRect(context, x, y, width, 32, 15, "rgba(39,29,83,0.9)", "rgba(255,255,255,0.5)")
    context.fillStyle = "#fff"
    context.textAlign = "center"; context.textBaseline = "middle"
    context.fillText((data.username || "Knight").slice(0, 18), point.x, y + 10)
    roundedRect(context, meterX, healthY, meterWidth, 3, 1.5, "rgba(255,255,255,0.2)")
    roundedRect(context, meterX, healthY, meterWidth * clamp(data.health, 0, 100) / 100, 3, 1.5, data.health > 35 ? palette.main : "#ffd45c")
    roundedRect(context, meterX, healChargeY, meterWidth, 2, 1, "rgba(123,241,168,0.2)")
    roundedRect(context, meterX, healChargeY, meterWidth * healCharge, 2, 1, "#7bf1a8")
  }

  drawDragon(context, dragon, now) {
    const point = this.arenaPoint(dragon.x, dragon.y)
    const scale = clamp(this.width / 860, 0.72, 1.22)
    const summonedAge = now - (this.dragonSummonedAt || now - 1200)
    const entrance = this.reduceMotion ? 1 : easeOutBack(clamp(summonedAge / 850, 0, 1))
    const hitAge = now - (this.dragonHitAt || -2000)
    const attackAge = now - (this.dragonAttackAt || -2000)
    const defeatedAge = now - (this.dragonDefeatedAt || now)
    const armorBreakAge = now - (this.dragonArmorBreakAt || -2000)
    const armorBroken = Date.parse(dragon.armor_broken_until || "") > Date.now()
    const breathing = 1 + Math.sin(now / 270) * 0.018
    const bob = Math.sin(now / 230) * 5
    const hitShake = hitAge < 260 ? Math.sin(hitAge / 18) * (1 - hitAge / 260) * 9 : 0
    const attackLunge = attackAge < 360 ? Math.sin(clamp(attackAge / 360, 0, 1) * Math.PI) * 15 : 0
    const defeatProgress = dragon.status === "defeated"
      ? easeInOutCubic(clamp(defeatedAge / 1100, 0, 1))
      : 0

    this.drawDragonAura(context, point, scale, now, dragon, armorBroken, armorBreakAge)

    context.save()
    context.translate(point.x + hitShake, point.y + bob + attackLunge + defeatProgress * 58)
    context.rotate(defeatProgress * 0.18 + (hitAge < 260 ? hitShake * 0.003 : 0))
    context.scale(entrance * breathing * (1 + defeatProgress * 0.08), entrance / breathing * (1 - defeatProgress * 0.22))
    context.globalAlpha = dragon.status === "defeated" ? 1 - defeatProgress * 0.7 : 1
    context.fillStyle = "rgba(46,31,72,0.25)"
    context.beginPath(); context.ellipse(0, 43 * scale, 76 * scale, 18 * scale, 0, 0, Math.PI * 2); context.fill()

    const dragonImage = this.gameImage("dragon")
    if (dragonImage) {
      const width = 194 * scale
      const height = width * dragonImage.naturalHeight / dragonImage.naturalWidth
      context.drawImage(dragonImage, -width / 2, -height * 0.67, width, height)
    } else {
      context.fillStyle = "#8d51bd"
      context.beginPath(); context.ellipse(0, -3 * scale, 48 * scale, 53 * scale, 0, 0, Math.PI * 2); context.fill()
      context.fillStyle = "#fff"; context.beginPath(); context.arc(-15 * scale, -18 * scale, 8 * scale, 0, Math.PI * 2); context.arc(15 * scale, -18 * scale, 8 * scale, 0, Math.PI * 2); context.fill()
    }

    if (armorBreakAge < 520) {
      const flash = 1 - armorBreakAge / 520
      context.globalCompositeOperation = "screen"
      context.globalAlpha = flash * 0.65
      context.fillStyle = "#ffffff"
      context.beginPath(); context.ellipse(0, -8 * scale, 80 * scale, 70 * scale, 0, 0, Math.PI * 2); context.fill()
    }
    context.restore()

    const barWidth = clamp(this.width * 0.22, 150, 230)
    const barX = point.x - barWidth / 2
    const barY = point.y + 73 * scale
    const maxHealth = Number(dragon.max_health) || DRAGON_MAX_HEALTH
    roundedRect(context, barX, barY, barWidth, 22, 11, "rgba(39,29,83,0.9)", "rgba(255,255,255,0.55)", 2)
    const healthGradient = context.createLinearGradient(barX, 0, barX + barWidth, 0)
    healthGradient.addColorStop(0, "#ff4d8d"); healthGradient.addColorStop(1, "#ffb347")
    roundedRect(context, barX + 4, barY + 4, (barWidth - 8) * clamp(dragon.health, 0, maxHealth) / maxHealth, 14, 7, healthGradient)
    context.fillStyle = "#fff"; context.font = "900 10px ui-rounded, system-ui, sans-serif"
    context.textAlign = "center"; context.textBaseline = "middle"
    context.fillText(`DRAGON · ${dragon.health} HP`, point.x, barY + 11)

    const badgeWidth = armorBroken ? 112 : 136
    roundedRect(
      context,
      point.x - badgeWidth / 2,
      barY + 27,
      badgeWidth,
      22,
      11,
      armorBroken ? "rgba(126,47,181,0.94)" : "rgba(40,29,80,0.94)",
      armorBroken ? "#f5b8ff" : "#ffd765",
      2
    )
    context.fillStyle = armorBroken ? "#fff" : "#ffe9a3"
    context.font = "900 9px ui-rounded, system-ui, sans-serif"
    context.fillText(armorBroken ? "ARMOR BROKEN!" : "RED + BLUE TOGETHER", point.x, barY + 38)

    if (dragon.phase === "telegraph") this.drawTelegraph(context, dragon, now)
  }

  drawDragonAura(context, point, scale, now, dragon, armorBroken, armorBreakAge) {
    const pulse = (Math.sin(now / 135) + 1) / 2
    const radiusX = (105 + pulse * 5) * scale
    const radiusY = (76 + pulse * 3) * scale
    context.save()
    context.translate(point.x, point.y - 4 * scale)

    if (armorBroken) {
      const burst = armorBreakAge < 600 ? 1 - armorBreakAge / 600 : 0
      context.globalAlpha = 0.22 + burst * 0.55
      context.strokeStyle = "#f6b5ff"
      context.lineWidth = 3 + burst * 8
      context.setLineDash([7, 12])
      context.lineDashOffset = -now / 18
      context.beginPath(); context.ellipse(0, 0, radiusX * (1 + burst * 0.35), radiusY * (1 + burst * 0.35), 0, 0, Math.PI * 2); context.stroke()
    } else {
      const redRecent = Date.now() - Date.parse(dragon.team_hits?.red || "") < 4000
      const blueRecent = Date.now() - Date.parse(dragon.team_hits?.blue || "") < 4000
      context.globalAlpha = 0.68 + pulse * 0.18
      context.lineWidth = 7
      context.lineCap = "round"
      context.strokeStyle = redRecent ? "#ff7891" : "rgba(255,120,145,0.32)"
      context.beginPath(); context.ellipse(0, 0, radiusX, radiusY, 0, Math.PI / 2, Math.PI * 1.5); context.stroke()
      context.strokeStyle = blueRecent ? "#75c8ff" : "rgba(117,200,255,0.32)"
      context.beginPath(); context.ellipse(0, 0, radiusX, radiusY, 0, -Math.PI / 2, Math.PI / 2); context.stroke()
      context.globalAlpha = 0.12 + pulse * 0.07
      context.fillStyle = "#d6b4ff"
      context.beginPath(); context.ellipse(0, 0, radiusX, radiusY, 0, 0, Math.PI * 2); context.fill()
    }
    context.restore()
  }

  drawTelegraph(context, dragon, now) {
    const target = this.arenaPoint(dragon.target_x, dragon.target_y)
    const source = this.arenaPoint(dragon.x, dragon.y)
    const pulse = (Math.sin(now / 95) + 1) / 2
    context.save()
    const beam = context.createLinearGradient(source.x, source.y, target.x, target.y)
    beam.addColorStop(0, `rgba(255,230,113,${0.3 + pulse * 0.35})`)
    beam.addColorStop(0.5, `rgba(255,104,91,${0.2 + pulse * 0.35})`)
    beam.addColorStop(1, "rgba(255,70,116,0.08)")
    context.strokeStyle = beam
    context.lineWidth = 10 + pulse * 7
    context.lineCap = "round"
    context.setLineDash([3, 14])
    context.lineDashOffset = -now / 12
    context.beginPath(); context.moveTo(source.x, source.y + 12); context.lineTo(target.x, target.y); context.stroke()
    context.strokeStyle = `rgba(255,87,76,${0.55 + pulse * 0.4})`
    context.lineWidth = 5
    context.setLineDash([12, 9])
    context.beginPath(); context.arc(target.x, target.y, 34 + pulse * 16, 0, Math.PI * 2); context.stroke()
    context.setLineDash([])
    context.fillStyle = `rgba(255,81,69,${0.12 + pulse * 0.11})`
    context.beginPath(); context.arc(target.x, target.y, 49, 0, Math.PI * 2); context.fill()
    roundedRect(context, target.x - 43, target.y - 77, 86, 28, 14, "#fff1ba", "#ff6b67", 2)
    context.fillStyle = "#8c2942"; context.font = "900 12px ui-rounded, system-ui, sans-serif"
    context.textAlign = "center"; context.textBaseline = "middle"; context.fillText("DODGE!", target.x, target.y - 63)
    context.restore()
  }

  drawImpactRings(context, delta) {
    this.impactRings = this.impactRings.filter(ring => {
      ring.life -= delta
      if (ring.life <= 0) return false
      const progress = 1 - ring.life / ring.maxLife
      const radius = lerp(ring.blocking ? 15 : 8, ring.blocking ? 52 : 42, easeOutCubic(progress))
      const alpha = 1 - progress

      context.save()
      context.translate(ring.x, ring.y)
      context.globalAlpha = alpha
      context.strokeStyle = ring.color
      context.lineWidth = lerp(7, 2, progress)
      context.beginPath(); context.arc(0, 0, radius, 0, Math.PI * 2); context.stroke()
      context.globalAlpha = alpha * 0.75
      context.strokeStyle = "#ffffff"
      context.lineWidth = lerp(3, 1, progress)
      context.beginPath(); context.arc(0, 0, radius * 0.72, 0, Math.PI * 2); context.stroke()

      if (!ring.blocking) {
        context.globalAlpha = alpha * 0.9
        context.strokeStyle = ring.color
        context.lineWidth = 4
        context.lineCap = "round"
        for (let index = 0; index < 8; index += 1) {
          const angle = index * Math.PI / 4
          context.beginPath()
          context.moveTo(Math.cos(angle) * (radius + 4), Math.sin(angle) * (radius + 4))
          context.lineTo(Math.cos(angle) * (radius + 14), Math.sin(angle) * (radius + 14))
          context.stroke()
        }
      }
      context.restore()
      return true
    })
  }

  drawParticles(context, delta) {
    this.particles = this.particles.filter(particle => {
      particle.life -= delta
      if (particle.life <= 0) return false
      particle.x += particle.vx * delta
      particle.y += particle.vy * delta
      const drag = Math.pow(particle.drag ?? 0.985, delta * 60)
      particle.vx *= drag
      particle.vy *= drag
      particle.vy += (particle.gravity ?? 130) * delta
      particle.angle = (particle.angle || 0) + (particle.spin || 0) * delta
      context.save()
      context.globalAlpha = clamp(particle.life / particle.maxLife, 0, 1)
      context.fillStyle = particle.color
      context.translate(particle.x, particle.y)
      if (particle.shape === "heart") {
        context.font = `${particle.size * 2.5}px system-ui`; context.fillText("♥", 0, 0)
      } else if (particle.shape === "dust") {
        const growth = 1 + (1 - particle.life / particle.maxLife) * 1.5
        context.beginPath(); context.ellipse(0, 0, particle.size * growth, particle.size * 0.55 * growth, 0, 0, Math.PI * 2); context.fill()
      } else if (particle.shape === "shard") {
        context.rotate(particle.angle)
        context.beginPath()
        context.moveTo(particle.size * 1.5, 0)
        context.lineTo(-particle.size * 0.8, -particle.size * 0.45)
        context.lineTo(-particle.size * 0.8, particle.size * 0.45)
        context.closePath()
        context.fill()
      } else {
        context.rotate(Math.atan2(particle.vy, particle.vx))
        context.fillRect(-particle.size * 1.4, -particle.size / 3, particle.size * 2.8, particle.size * 0.66)
      }
      context.restore()
      return true
    })
  }

  drawWaiting(context) {
    roundedRect(context, this.width / 2 - 150, this.height / 2 - 38, 300, 76, 24, "rgba(39,29,83,0.88)", "rgba(255,255,255,0.6)", 2)
    context.fillStyle = "#fff7df"; context.textAlign = "center"; context.textBaseline = "middle"
    context.font = "900 18px ui-rounded, system-ui, sans-serif"
    context.fillText("KNIGHTS, TO THE ARENA!", this.width / 2, this.height / 2 - 8)
    context.font = "600 12px ui-rounded, system-ui, sans-serif"; context.fillStyle = "#dcd7ff"
    context.fillText("Waiting for players…", this.width / 2, this.height / 2 + 18)
  }

  destroy() {
    cancelAnimationFrame(this.animationFrame)
    this.resizeObserver.disconnect()
  }
}

export const RecentlyKnightedArena = {
  mounted() {
    this.arena = new KnightArena(this.el)
    try {
      this.arena.update(JSON.parse(this.el.dataset.battleState || "{}"))
    } catch (_error) {
      this.arena.update({players: {}})
    }
    this.handleEvent("knight-state", state => this.arena.update(state))
  },
  destroyed() {
    this.arena?.destroy()
  }
}
