-- FALLEN UI BASE SAFE MODE
-- v146: Infernal-style No Recoil port corrected (input fallback, camera API, viewport bounds).
-- Feature modules can be disabled later without deleting UI code.

-- Loader/menu transition gate.
_G.FallenSurvivalLoaded = false
_G.FallenMenuReady = false

-- Menu boot state for loader integration.
_G.FallenLua_Menu = _G.FallenLua_Menu or {}
if _G.FallenLua_Menu.visible == nil then
    _G.FallenLua_Menu.visible = false
end

-- =========================================================
-- Fallen-lua Menu v4.5
-- Custom Lua API / Drawing.* implementation
--
-- Toggle: RIGHT SHIFT (VK_RSHIFT / 0xA1)
--
-- This version is rebuilt to match the supplied reference:
--   * genuinely rounded outer window
--   * rounded sidebar/content corners
--   * rounded cards, toggles, sliders, dropdowns
--   * alpha-safe rounded corners (no dark overlap spots)
--   * animated toggles + smooth draggable sliders
--   * Matcha-like layout, but branded "Fallen-lua"
-- =========================================================

local SYS = "[Fallen-lua] "

local D = nil
pcall(function() D = Drawing end)

local function draw_fn(name)
    local fn = nil
    if type(D) == "table" then fn = D[name] end
    if type(fn) ~= "function" then
        pcall(function() fn = _G[name] end)
    end
    return type(fn) == "function" and fn or nil
end

local DrawBoxFilled = draw_fn("DrawBoxFilled")
local DrawBox = draw_fn("DrawBox")
local DrawLine = draw_fn("DrawLine")
local DrawCircle = draw_fn("DrawCircle")
local DrawCircleFilled = draw_fn("DrawCircleFilled")
local DrawText = draw_fn("DrawText")
local DrawTextWithOutline = draw_fn("DrawTextWithOutline")
local LoadImage = draw_fn("LoadImage")
local IsImageReady = draw_fn("IsImageReady")
local IsImageFailed = draw_fn("IsImageFailed")
local DrawImage = draw_fn("DrawImage")


-- Persistent image cache, with a status report for Armor/Dropped/World ESP.
-- Only decoded image bytes are written. URLs still fall back to network loading.
do
    local network_load_image = LoadImage
    local load_file = draw_fn("LoadImageFromFile") or network_load_image
    local cache = {
        folder = "C:\\blueberry\\fallen_assets\\",
        hits = {}, missing = {}, failed = {}, aliases = {},
        records = {}, legacy_sources = {}, not_found = {}, record_error = {},
        downloaded = 0, reused = 0, errors = 0,
        attempt_count = 0,
        url_attempts = {}, retryable = {}, retry_after = {},
        max_attempts = 3,
    }
    _G.FALLEN_IMAGE_DISK_CACHE = cache

    local function remote(url)
        return type(url) == "string"
            and (url:sub(1, 7) == "http://" or url:sub(1, 8) == "https://")
    end

    local function is_static_image(url)
        if not remote(url) then return false end
        local low = string.lower(url)
        if not cache.aliases[url] and (
            low:find("rbxcdn.com", 1, true)
            or low:find("thumbnails.roblox.com", 1, true)
        ) then return false end
        return true
    end

    local function cache_key(source)
        local a, b = 1, 7
        for i = 1, #source do
            local n = string.byte(source, i)
            a = (a * 131 + n) % 2147483647
            b = (b * 65599 + n) % 2147483629
        end
        return cache.folder .. string.format("%08x_%08x_%d", a, b, #source)
    end

    local function image_ext(data)
        if type(data) ~= "string" or #data < 24 then return nil end
        if data:sub(1, 8) == "\137PNG\r\n\26\n" then return ".png" end
        if data:sub(1, 3) == "\255\216\255" then return ".jpg" end
        if data:sub(1, 6) == "GIF87a" or data:sub(1, 6) == "GIF89a" then return ".gif" end
        if data:sub(1, 2) == "BM" then return ".bmp" end
        return nil
    end

    local function host_of(url)
        return (type(url) == "string" and url:match("^https?://([^/]+)")) or "unknown"
    end

    -- Fandom exposes the SAME image through URLs with different cb/format
    -- queries and different /revision/latest/scale-to-width-down sizes.
    -- They must share a cache identity (including Armor vs Dropped Items).
    -- Other providers retain the complete URL to avoid false matches.
    local function identity(url)
        if type(url) ~= "string" then return url end
        if url:find("https://static.wikia.nocookie.net/", 1, true) == 1
            or url:find("http://static.wikia.nocookie.net/", 1, true) == 1
        then
            local base = url:match("^(.-)/revision/")
            if base then return base end
            return url:match("^([^?]+)") or url
        end
        return url
    end
    cache.identity = identity

    -- Known unavailable image sources from the user's v137 cache report.
    -- Match Fandom by image identity, not query/resize URL; preserve any
    -- already cached image and keep the ESP item itself in the data tables.
    cache.blocked = {
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/0/06/Tape.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/0/09/Power_Cell.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/0/0e/Thread.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/1/16/Metal_Scraps.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/2/28/Chocolate_Bar.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/2/2d/Semi_Receiver.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Pistol_Receiver.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/4/4d/Milk.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/4/4d/Tarp.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/5/5c/Metal_Plating.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Body_Bag.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/6/6e/Blade.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/6/6e/Pipe.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Fish_Can.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/8/80/Rifle_Receiver1.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/9/94/SMG_Receiver.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Circuit_Boards.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/b/b2/Rope.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/c/c4/Copper_Cogs.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/c/cf/Spring.png"] = true,
        ["https://static.wikia.nocookie.net/fallen-survival-new/images/e/e7/Glue.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-large-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-coffin-storage-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-large-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-medium-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-transport-minicopter-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-trap-bear-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2022/04/rust-trap-landmine-homemade-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-largebackpack-300x300.png"] = true,
        ["https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-smallbackpack-300x300.png"] = true,
    }

    function cache.is_blocked(url)
        return cache.blocked[identity(url)] == true
    end

    local function attach_legacy(id, url)
        if not remote(url) then return end
        local group = cache.legacy_sources[id]
        if not group then
            group = { list = {}, seen = {} }
            cache.legacy_sources[id] = group
        end
        if not group.seen[url] then
            group.seen[url] = true
            group.list[#group.list + 1] = url
            cache.missing[id] = nil
        end
    end

    function cache.register_group(urls, category, name)
        if type(urls) ~= "table" then return end
        local source = urls[1]
        if not remote(source) then return end
        if not cache.records[source] then
            cache.records[source] = {
                category = tostring(category or "Other"),
                name = tostring(name or source:match("/([^/?]+)") or "image"),
            }
        end
        local id = identity(source)
        attach_legacy(id, source)
        for _, url in ipairs(urls) do
            if remote(url) then
                cache.aliases[url] = source
                if identity(url) == id then
                    attach_legacy(id, url)
                end
            end
        end
    end

    -- Probe the new canonical filename AND older v133-v136 hashed filenames.
    -- Do not require users to delete/re-download existing cache files.
    function cache.lookup(url)
        if not is_static_image(url) then return nil end
        local source = cache.aliases[url] or url
        local id = identity(source)
        if cache.hits[id] then return cache.hits[id] end
        if cache.missing[id] then return nil end
        if type(read_file) ~= "function" then return nil end
        local probes = { id }
        if source ~= id then probes[#probes + 1] = source end
        if url ~= id and url ~= source then probes[#probes + 1] = url end
        local legacy = cache.legacy_sources[id]
        if legacy then
            for _, old_source in ipairs(legacy.list) do
                probes[#probes + 1] = old_source
            end
        end
        local seen = {}
        for _, probe in ipairs(probes) do
            if not seen[probe] then
                seen[probe] = true
                local base = cache_key(probe)
                for _, ext in ipairs({ ".png", ".jpg", ".gif", ".bmp" }) do
                    local path = base .. ext
                    local ok, data = pcall(read_file, path)
                    if ok and image_ext(data) == ext then
                        cache.hits[id] = path
                        cache.reused = cache.reused + 1
                        return path
                    end
                end
            end
        end
        cache.missing[id] = true
        return nil
    end

    function cache.is_permanent_missing(url)
        return cache.is_blocked(url)
            or cache.not_found[identity(url)] == true
    end

    -- Retry transient failures in later preload passes, within ONE launch.
    -- A failure on one Fandom/CDN URL must NEVER blacklist the entire host.
    function cache.retry_time(urls)
        local latest = nil
        if type(urls) ~= "table" then return nil end
        for _, url in ipairs(urls) do
            if cache.retryable[url] == true
                and not cache.is_permanent_missing(url)
                and (cache.url_attempts[url] or 0) < cache.max_attempts
            then
                local at = cache.retry_after[url] or 0
                if not latest or at > latest then latest = at end
            end
        end
        return latest
    end

    -- Http.get blocks this runtime; one request per loader tick, not all
    -- at once in a frozen frame. The queue keeps the loader open until
    -- every known asset has had its retries or returned a non-retryable error.
    function cache.download(source, image_url)
        if not is_static_image(source) or not remote(image_url) then return nil end
        local file = cache.lookup(source)
        if file then return file end
        if cache.is_permanent_missing(image_url) then return nil end
        if type(Http) ~= "table" or type(Http.get) ~= "function"
            or type(write_file) ~= "function"
            or type(read_file) ~= "function"
        then
            cache.failed[image_url] = "missing Http.get/read_file/write_file"
            cache.retryable[image_url] = false
            cache.errors = cache.errors + 1
            return nil
        end

        local attempts = cache.url_attempts[image_url] or 0
        if attempts >= cache.max_attempts
            or cache.retryable[image_url] == false
            or (cache.retry_after[image_url] or 0) > tick()
        then
            return nil
        end
        attempts = attempts + 1
        cache.url_attempts[image_url] = attempts
        local host = host_of(image_url)
        local options = { timeout_ms = 8000 }
        if host == "static.wikia.nocookie.net" then
            options.headers = {
                Accept = "image/png,image/jpeg,image/gif,image/*;q=0.7",
                Referer = "https://fallen-survival-new.fandom.com/",
            }
        end
        cache.attempt_count = cache.attempt_count + 1
        local ok, success, status, body, err = pcall(Http.get, image_url, options)
        local code = tonumber(status) or 0
        local ext = ok and success and code == 200 and image_ext(body)
        if not ext then
            local why
            if not ok then
                why = "HTTP exception: " .. tostring(success)
            elseif not success then
                why = "HTTP error: " .. tostring(err or status)
            else
                why = "HTTP " .. tostring(status)
                if code == 200 then
                    why = why .. " (response is not PNG/JPG/GIF/BMP)"
                end
            end
            cache.failed[image_url] = why
            cache.record_error[identity(source)] = why
            cache.errors = cache.errors + 1
            -- A missing Fandom file will remain missing at every resized URL.
            -- Never send 4 identical 404 requests for different dimensions.
            if code == 404 and image_url:find("wikia.nocookie.net", 1, true) then
                cache.not_found[identity(image_url)] = true
            end
            -- Retry a timeout, connection loss, 429, or server error.
            -- A 403/404 is not cured by restarting or by retrying in a loop.
            -- A 200 response containing HTML gets one extra chance.
            local transient = not ok or not success or code == 0
                or code == 408 or code == 429 or code >= 500
                or (code == 200 and attempts < 2)
            cache.retryable[image_url] = transient
                and attempts < cache.max_attempts
            if cache.retryable[image_url] then
                local delay = code == 429 and 3.0 or 0.9
                cache.retry_after[image_url] = tick() + delay * attempts
            end
            return nil
        end

        local source_key = identity(cache.aliases[source] or source)
        file = cache_key(source_key) .. ext
        local wrote, saved = pcall(write_file, file, body)
        if not wrote or saved ~= true then
            cache.failed[image_url] = "Cannot write " .. tostring(file)
            cache.retryable[image_url] = false
            cache.errors = cache.errors + 1
            return nil
        end
        local read_ok, verified = pcall(read_file, file)
        if not read_ok or verified ~= body then
            cache.failed[image_url] = "Saved bytes could not be verified"
            cache.retryable[image_url] = false
            cache.errors = cache.errors + 1
            return nil
        end
        cache.hits[source_key] = file
        cache.missing[source_key] = nil
        cache.record_error[source_key] = nil
        cache.failed[image_url] = nil
        cache.retryable[image_url] = false
        cache.downloaded = cache.downloaded + 1
        return file
    end

    cache.is_remote = remote
    cache.is_static_image = is_static_image
    if type(network_load_image) == "function" then
        LoadImage = function(url)
            if not is_static_image(url) then
                if type(url) == "string"
                    and url:sub(1, #cache.folder) == cache.folder
                then return load_file(url) end
                return network_load_image(url)
            end
            local file = cache.lookup(url)
            if file then
                local ok, handle = pcall(load_file, file)
                if ok and handle then return handle end
            end
            -- Never contact an endpoint known to return 403/404/HTML.
            -- Previously cached images remain usable even if blacklisted.
            if cache.is_blocked(url) then return nil end
            return network_load_image(url)
        end
    end
end

if type(DrawBoxFilled) ~= "function"
    or type(DrawBox) ~= "function"
    or type(DrawLine) ~= "function"
    or type(DrawCircleFilled) ~= "function"
    or type(DrawText) ~= "function"
then
    warn(SYS .. "Drawing API incomplete")
    warn(SYS .. "need DrawBoxFilled/DrawBox/DrawLine/DrawCircleFilled/DrawText")
    return
end

if type(hooks) ~= "table" or type(hooks.on_render) ~= "function" then
    warn(SYS .. "hooks.on_render is required")
    return
end

-- =========================================================
-- Persistent state
-- =========================================================

_G.FallenLua_Menu = _G.FallenLua_Menu or {}
local S = _G.FallenLua_Menu

-- Retire legacy v140-v142 No Recoil render callbacks after reinjection.
-- Preserve all other persistent menu settings and gameplay features.
_G.FALLEN_NO_RECOIL_GENERATION =
    (tonumber(_G.FALLEN_NO_RECOIL_GENERATION) or 0) + 1
if type(_G.FALLEN_NO_RECOIL_RESTORE) == "function" then
    pcall(_G.FALLEN_NO_RECOIL_RESTORE)
end
_G.FALLEN_NO_RECOIL_RESTORE = nil
S.no_recoil_enabled = nil

local defaults = {
    visible = true,
    tab = 1,
    visuals_subtab = 0, -- 0 = Visuals, 1 = World, 2 = Armor
    anim = 1,

    -- Aimbot page
    aim_enabled = false,
    aim_auto_prediction = false,
    sticky_aim = false,
    -- Recoil Control (ported from Infernal logic, adapted to Blueberry Drawing API).
    rcs_enabled = false,
    rcs_strength = 100,
    rcs_sideways = false,
    rcs_smooth = 35,
    rcs_humanize = 0,

    -- The original pasted Aimbot uses VK 0x06 (Mouse5).
    aim_hold_key = 0x06,
    aim_bind_mode = "Hold",
    aim_bind_visible = true,
    aim_max_dist = 1200,
    aim_target_part = "Head",

    -- Aim FOV
    aim_fov_enabled = false,
    aim_fov_size = 50,

    -- HSV picker state. Saturation 0 = white by default.
    aim_fov_h = 0.66,
    aim_fov_s = 0.00,
    aim_fov_v = 1.00,
    aim_fov_alpha = 100,

    -- FOV glow ring.
    aim_fov_glow_enabled = false,
    aim_fov_filled = false,
    aim_fov_glow_strength = 60,
    aim_fov_glow_spread = 6,
    aim_fov_glow_h = 0.66,
    aim_fov_glow_s = 0.10,
    aim_fov_glow_v = 1.00,
    aim_fov_glow_alpha = 70,

    -- Misc built-in cheat features.
    misc_fly_enabled = false,
    misc_upside_down_enabled = false,
    misc_fps_enabled = false,

    -- Bullet Tracers / Misc.
    bullet_tracer_enabled = false,
    bullet_tracer_style = "Neon",
    bullet_tracer_animation = "None",
    bullet_tracer_life = 1.20,
    bullet_tracer_reveal = 0.22,
    bullet_tracer_thickness = 2.0,
    bullet_tracer_delay = 0.13,

    bullet_tracer_h = 0.58,
    bullet_tracer_s = 0.55,
    bullet_tracer_v = 1.00,
    bullet_tracer_alpha = 100,
    bullet_tracer_image_test_enabled = false,

    -- Visual hit effect: fires only when the locked Aimbot target loses HP.
    hit_effect_enabled = false,
    hit_effect_style = "Spark",
    hit_effect_size = 0.65,
    -- Armor ESP.
    armor_esp_enabled = false,
    armor_esp_mode = "Normal",
    armor_show_weapon = true,
    armor_onplayer_background = false,
    armor_onplayer_glass = false,
    armor_esp_size = 18,
    armor_esp_range = 1200,
    armor_esp_smooth = 0,

    -- Normal Armor ESP panel glow.
    armor_glow_enabled = true,
    armor_glow_strength = 100,
    armor_glow_spread = 14,
    armor_glow_h = 0.62,
    armor_glow_s = 0.38,
    armor_glow_v = 1.00,
    armor_glow_alpha = 85,

    -- Menu appearance.
    menu_scale_percent = 100,
    menu_type = "default",

    -- Real two-color diagonal Gradient menu style.
    -- Color 1 = top-right, Color 2 = bottom-left.
    -- Color 1: black (top-right).
    menu_gradient_a_h = 0.00,
    menu_gradient_a_s = 0.00,
    menu_gradient_a_v = 0.00,
    menu_gradient_a_alpha = 100,

    -- Color 2: blue (bottom-left).
    menu_gradient_b_h = 0.625,
    menu_gradient_b_s = 0.85,
    menu_gradient_b_v = 0.85,
    menu_gradient_b_alpha = 100,

    -- Menu accent/style color. Changes small UI accents only; never the shell/background.
    -- Neverlose-source accent: RGB(0.30, 0.49, 1.00).
    menu_style_h = 0.6214285714,
    menu_style_s = 0.70,
    menu_style_v = 1.00,
    menu_style_alpha = 100,

    -- Source menu has no outer glow. Keep the setting available, default it off.
    menu_glow_enabled = false,
    menu_glow_strength = 0,

    -- Animated menu-background weather.
    menu_snow = false,
    menu_rain = false,
    menu_lightning = false,
    menu_dark_background = false,

    -- Hotkeys overlay.
    keybinds_list_enabled = false,

    -- Normalized screen position so drag placement scales with resolution.
    hotkeys_pos_x = 0.008,
    hotkeys_pos_y = 0.042,

    -- Custom profile avatar editor.
    avatar_display_size = 38,
    avatar_crop_zoom = 1.00,
    avatar_crop_pan_x = 0.00,
    avatar_crop_pan_y = 0.00,

    -- Hidden option revealed only after triple-clicking the brand.
    secret_enabled = false,
    secret_crosshair = false,
    secret_crosshair_size = 16,
    secret_crosshair_style = "Sharp",
    secret_crosshair_rotate = false,
    secret_crosshair_h = 0,
    secret_crosshair_s = 0,
    secret_crosshair_v = 1,
    secret_crosshair_alpha = 100,

    secret_desync_enabled = false,

    -- Main UI outer glow color (HSV + alpha, same picker system as Aim FOV).
    menu_glow_h = 0.00,
    menu_glow_s = 0.00,
    menu_glow_v = 0.00,
    menu_glow_alpha = 100,

    -- Visuals / Resource ESP
    -- Legacy global master is synchronized from the three compact groups below.
    world_esp_enabled = false,
    world_node_esp_enabled = false,
    world_plant_esp_enabled = false,
    world_base_esp_enabled = false,
    world_dropped_esp_enabled = false,
    world_body_bag_esp_enabled = false,
    world_grenade_esp_enabled = false,

    -- Visual Grenade: 3-second timer ring + flight trail.
    world_color_grenade_h = 0.0200,
    world_color_grenade_s = 0.8500,
    world_color_grenade_v = 1.0000,
    world_color_grenade_alpha = 100,
    world_grenade_trail_enabled = true,
    world_grenade_trail_thickness = 2.4,

    world_stone_node = false,
    world_metal_node = false,
    world_phosphate_node = false,

    world_corn_plant = false,
    world_tomato_plant = false,
    world_pumpkin_plant = false,
    world_lemon_plant = false,
    world_raspberry_plant = false,
    world_blueberry_plant = false,
    world_wool_plant = false,

    -- Legacy Base master field (unused now).
    -- Base/House ESP is controlled per component below.
    world_base_all = false,

    world_max_dist = 500,
    world_show_names = true,
    world_show_distance = true,
    world_show_icons = false,
    world_fade_distance = false,
    world_icon_size = 18,

    -- Per-resource ESP colors. Same HSV + alpha model as Aim FOV.
    world_color_stone_node_h = 0.0000,
    world_color_stone_node_s = 0.0000,
    world_color_stone_node_v = 0.5500,
    world_color_stone_node_alpha = 100,

    world_color_metal_node_h = 0.0952,
    world_color_metal_node_s = 0.5000,
    world_color_metal_node_v = 0.7000,
    world_color_metal_node_alpha = 100,

    world_color_phosphate_node_h = 0.3333,
    world_color_phosphate_node_s = 0.7059,
    world_color_phosphate_node_v = 0.8500,
    world_color_phosphate_node_alpha = 100,

    -- Dropped item text/icon tint. Icons themselves keep their PNG colors.
    world_color_dropped_item_h = 0.1333,
    world_color_dropped_item_s = 0.9500,
    world_color_dropped_item_v = 1.0000,
    world_color_dropped_item_alpha = 100,

    -- Body Bag ESP tint. The body-bag PNG keeps its own image colors.
    world_color_body_bag_h = 0.9500,
    world_color_body_bag_s = 0.2600,
    world_color_body_bag_v = 1.0000,
    world_color_body_bag_alpha = 100,

    world_color_wool_plant_h = 0.0000,
    world_color_wool_plant_s = 0.0000,
    world_color_wool_plant_v = 0.9000,
    world_color_wool_plant_alpha = 100,

    world_color_corn_plant_h = 0.1444,
    world_color_corn_plant_s = 0.7500,
    world_color_corn_plant_v = 1.0000,
    world_color_corn_plant_alpha = 100,

    world_color_tomato_plant_h = 0.0000,
    world_color_tomato_plant_s = 0.7000,
    world_color_tomato_plant_v = 1.0000,
    world_color_tomato_plant_alpha = 100,

    world_color_pumpkin_plant_h = 0.0741,
    world_color_pumpkin_plant_s = 0.9000,
    world_color_pumpkin_plant_v = 1.0000,
    world_color_pumpkin_plant_alpha = 100,

    world_color_lemon_plant_h = 0.1667,
    world_color_lemon_plant_s = 0.7000,
    world_color_lemon_plant_v = 1.0000,
    world_color_lemon_plant_alpha = 100,

    world_color_raspberry_plant_h = 0.9286,
    world_color_raspberry_plant_s = 0.7778,
    world_color_raspberry_plant_v = 0.9000,
    world_color_raspberry_plant_alpha = 100,

    world_color_blueberry_plant_h = 0.6548,
    world_color_blueberry_plant_s = 0.7000,
    world_color_blueberry_plant_v = 1.0000,
    world_color_blueberry_plant_alpha = 100,

    -- Icon ring / outline color.
    world_icon_border_h = 0.6250,
    world_icon_border_s = 0.55,
    world_icon_border_v = 1.00,
    world_icon_border_alpha = 100,

    -- Resource icon glow.
    world_icon_glow_enabled = false,
    world_icon_glow_strength = 60,
    world_icon_glow_spread = 6,
    world_icon_glow_h = 0.6250,
    world_icon_glow_s = 0.55,
    world_icon_glow_v = 1.00,
    world_icon_glow_alpha = 70,

    silent_enabled = false,
    silent_team_check = true,
    silent_sticky_aim = false,
    silent_max_dist = 1200,
    silent_target_part = "Head",
    silent_key = 0,
    silent_bind_mode = "Hold",
    silent_bind_visible = true,

    -- Silent FOV is independent from our custom Aimbot FOV.
    silent_fov_enabled = false,
    silent_fov = 180,

    -- Silent FOV visual/color.
    silent_fov_h = 0.66,
    silent_fov_s = 0.00,
    silent_fov_v = 1.00,
    silent_fov_alpha = 100,

    -- Silent FOV glow (same feature set as our custom Aimbot FOV).
    silent_fov_glow_enabled = false,
    silent_fov_filled = false,
    silent_fov_glow_strength = 60,
    silent_fov_glow_spread = 6,
    silent_fov_glow_h = 0.66,
    silent_fov_glow_s = 0.10,
    silent_fov_glow_v = 1.00,
    silent_fov_glow_alpha = 70,

    silent_magic_bullet = false,

    trigger_enabled = false,
    visuals_enabled = false,
    world_enabled = false,
    character_enabled = false,
    npc_enabled = false,
    teams_enabled = false,
}

for k, v in pairs(defaults) do
    if S[k] == nil then S[k] = v end
end

-- The menu now uses only the Neverlose Default surface style.
-- Override any stale value from the persistent _G menu state.
S.menu_type = "default"

-- One-time migration to the supplied Neverlose-source base style.
-- The user can still change these later from Menu settings.
if S.neverlose_source_ui_v1 ~= true then
    S.menu_type = "default"
    S.menu_style_h = 0.6214285714
    S.menu_style_s = 0.70
    S.menu_style_v = 1.00
    S.menu_style_alpha = 100
    S.menu_glow_strength = 0
    S.neverlose_source_ui_v1 = true
end

-- Current menu exposes Aimbot + Visuals + Misc.
-- Clamp stale state from older builds to an available tab.
if tonumber(S.tab) ~= 1
    and tonumber(S.tab) ~= 2
    and tonumber(S.tab) ~= 3
    and tonumber(S.tab) ~= 5
then
    S.tab = 1
end

-- =========================================================
-- Palette from the reference screenshot
-- =========================================================

local C = {
    -- Exact/custom source colors from gui.hpp + StyleColorsDark.
    shadow          = { 0.000, 0.000, 0.000, 0.13 },

    outer           = { 0.008, 0.008, 0.008, 1.00 },
    sidebar         = { 0.008, 0.008, 0.008, 0.90 },
    content         = { 0.008, 0.008, 0.008, 1.00 },

    group_box_bg    = { 0.019, 0.035, 0.062, 1.00 },
    frame_inactive  = { 0.023, 0.039, 0.070, 1.00 },
    frame_active    = { 0.043, 0.070, 0.137, 1.00 },

    button          = { 0.031, 0.035, 0.058, 1.00 },
    button_hovered  = { 0.050, 0.054, 0.078, 1.00 },
    button_active   = { 0.070, 0.074, 0.098, 1.00 },

    card            = { 0.019, 0.035, 0.062, 1.00 },
    card_hover      = { 0.050, 0.054, 0.078, 1.00 },
    selected        = { 0.043, 0.070, 0.137, 0.80 },

    border          = { 1.000, 1.000, 1.000, 0.03 },
    divider         = { 1.000, 1.000, 1.000, 0.03 },

    text            = { 1.000, 1.000, 1.000, 1.00 },
    text_dim        = { 0.510, 0.520, 0.560, 1.00 },
    text_faint      = { 1.000, 1.000, 1.000, 0.50 },

    accent          = { 0.300, 0.490, 1.000, 1.00 },
    accent_dim      = { 0.043, 0.070, 0.137, 1.00 },
    accent_soft     = { 0.043, 0.070, 0.137, 0.65 },

    toggle_off      = { 0.023, 0.039, 0.070, 1.00 },
    toggle_knob     = { 0.510, 0.520, 0.560, 1.00 },
    white           = { 1.000, 1.000, 1.000, 1.00 },
}

-- =========================================================
-- Layout
-- =========================================================

local WIN_W = 690
local WIN_H = 500
local SIDEBAR_W = 170
local OUTER_R = 8

local VK_RSHIFT = 0xA1
local VK_LBUTTON = 0x01
local VK_RBUTTON = 0x02

local prev_rshift = false
local prev_lmb = false
local prev_rmb = false

-- Per-widget animation state.
-- Kept outside _G because it is visual-only and can be rebuilt safely.
local A = {
    toggles = {},
    slider_target = {},
    slider_visual = {},
    slider_knob = {},
    active_slider = nil,

    -- Smooth draggable menu position.
    menu_cx = nil,
    menu_cy = nil,
    menu_target_cx = nil,
    menu_target_cy = nil,
    menu_dragging = false,
    menu_drag_off_x = 0,
    menu_drag_off_y = 0,

    -- Whole-menu open/close animation.
    menu_open = 0,
    menu_open_target = 0,

    -- Clickable numeric value boxes.
    numeric = {
        active_key = nil,
        buffer = "",
        replace_on_type = false,
        minv = 0,
        maxv = 0,
        fmt = "int",
        original = nil,
        prev = {},
    },

    -- FOV color picker overlay.
    fov_picker_open = false,
    fov_picker_drag = nil,

    -- Editable HEX / alpha fields shared by Aim + Visuals color pickers.
    color_input = {
        focus = false,
        kind = nil,
        prefix = nil,
        buffer = "",
        replace_on_type = false,
        prev = {},
        original_h = nil,
        original_s = nil,
        original_v = nil,
        original_alpha = nil,
    },

    -- Aimbot settings / bind capture.
    aim_settings_open = false,
    aim_settings_anim = 0,
    aim_settings_last_t = nil,

    -- Aimbot FOV glow popup.
    fov_settings_open = false,
    fov_settings_anim = 0,
    fov_settings_last_t = nil,

    -- Silent FOV glow popup (completely separate from Aimbot).
    silent_fov_settings_open = false,
    silent_fov_settings_anim = 0,
    silent_fov_settings_last_t = nil,

    -- Damage Numbers three-dots settings popup.
    damage_numbers_settings_open = false,
    damage_numbers_settings_anim = 0,
    damage_numbers_settings_last_t = nil,

    -- Body-part dropdown inside Aimbot settings.
    aim_part_dropdown_open = false,
    aim_part_dropdown_anim = 0,
    aim_part_dropdown_last_t = nil,

    -- Silent Hit Part dropdown: same animated expansion style as Settings.
    silent_part_dropdown_open = false,
    silent_part_dropdown_anim = 0,
    silent_part_dropdown_last_t = nil,
    silent_distance_page_seen = false,
    silent_distance_force_sync = false,

    -- Silent live keybind capture.
    silent_bind_listening = false,
    silent_bind_wait_release = false,
    silent_bind_prev = {},

    aim_bind_listening = false,
    aim_bind_wait_release = false,
    aim_bind_prev = {},

    -- Shared RMB bind editor, with the same fade for both bindable features.
    bind_context = nil,
    bind_popup_x = 0,
    bind_popup_y = 0,
    bind_popup_anim = 0,
    bind_popup_last_t = nil,
    bind_submenu_open = false,
    bind_submenu_anim = 0,
    bind_latch_aim = false,
    bind_latch_silent = false,
    bind_prev_aim = false,
    bind_prev_silent = false,

    -- Bullet Tracer style dropdown.
    bullet_tracer_style_open = false,
    bullet_tracer_style_anim = 0,
    bullet_tracer_style_last_t = nil,

    -- Bullet Tracer animation dropdown.
    bullet_tracer_animation_open = false,
    bullet_tracer_animation_anim = 0,
    bullet_tracer_animation_last_t = nil,

    -- Secret crosshair style dropdown / runtime.
    secret_crosshair_style_open = false,
    secret_crosshair_style_anim = 0,
    secret_crosshair_style_last_t = nil,
    secret_crosshair_angle = 0,
    secret_crosshair_render_last_t = nil,

    secret_desync_module = nil,
    secret_desync_last_state = nil,

    -- Misc FPS FastFlags runtime.
    misc_fps_last_state = false,
    misc_fps_original = {},
    misc_fps_applied = {},

    -- Shot on air runtime.
    -- Temporarily owns Fly + Upside Down only while Space is held.
    hit_effect_style_open = false,
    hit_effect_style_anim = 0,
    hit_effect_style_last_t = nil,

    -- Armor ESP runtime/UI state.
    armor_mode_dropdown_open = false,
    armor_mode_dropdown_anim = 0,
    armor_mode_dropdown_last_t = nil,

    -- Animated conditional On Player options.
    armor_onplayer_options_anim = 0,
    armor_onplayer_options_last_t = nil,

    armor_settings_open = false,
    armor_settings_anim = 0,
    armor_settings_last_t = nil,

    armor_target_alpha = 0,
    armor_target_addr = nil,

    -- Draggable Normal Armor ESP panel, matching the supplied working Lua.
    armor_hotbar_x = nil,
    armor_hotbar_y = nil,
    armor_draw_x = nil,
    armor_draw_y = nil,
    armor_dragging = false,
    armor_drag_dx = 0,
    armor_drag_dy = 0,
    armor_hotbar_vertical = false,
    armor_panel_pulse_until = 0,
    armor_last_target_key = nil,

    armor_item_cache = {},
    armor_icon_cache = {},
    armor_screen_smooth = {},

    -- Resource ESP settings popup.
    world_settings_open = false,
    world_settings_anim = 0,
    world_settings_last_t = nil,
    world_settings_group = nil,

    -- Reusable HSV picker for resource colors and icon border.
    world_color_picker_key = nil,
    world_color_picker_open = false,
    world_color_picker_drag = nil,

    -- Shared animated picker for World / House / Glow / Aimbot FOV.
    -- Context anchors are captured in real screen coordinates on click.
    world_color_picker_anim = 0,
    world_color_picker_last_t = nil,
    world_color_picker_anchor_x = 0,
    world_color_picker_anchor_y = 0,
    world_color_picker_anchor_w = 18,
    world_color_picker_anchor_h = 18,

    -- Configs dropdown / text input.
    config_open = false,
    config_anim = 0,
    config_last_t = nil,
    config_input_focus = false,
    config_input_buffer = "",
    config_key_prev = {},
    config_selected = nil,
    config_list_page = 1,

    -- Search modal: kept separate from saved user settings.
    search_open = false,
    search_anim = 0,
    search_field_anim = 0,
    search_query = "",
    search_prev_keys = {},
    search_results_anim = 0,
    search_last_query = "",

    -- Smooth left-sidebar tab transition.
    sidebar_indicator_y = nil,
    sidebar_indicator_last_t = nil,
    sidebar_tab_anim = {},

    -- RMB-expandable nested Visuals tabs.
    visuals_expanded = false,
    visuals_expand_anim = 0,
    visuals_expand_last_t = nil,

    -- Smooth nested Visuals selector (World <-> Armor).
    visuals_child_indicator_y = nil,
    visuals_child_indicator_alpha = 0,

    -- Shared fast text hover animation state.
    text_hover_anim = {},
    text_hover_time = {},

    -- Menu-background weather particles.
    weather_snow = {},
    weather_rain = {},
    weather_splashes = {},

    -- Snow that has landed on the TOP edge of the menu.
    -- Stored relative to the menu so it follows menu dragging.
    weather_snow_bank = {},
    weather_mouse_x = nil,
    weather_mouse_y = nil,

    -- Previous menu position is used to give resting snow real inertia.
    weather_menu_last_x = nil,
    weather_menu_last_y = nil,

    weather_snow_spawn = 0,
    weather_rain_spawn = 0,
    weather_last_t = nil,
    weather_snow_alpha = 0,
    weather_rain_alpha = 0,
    weather_lightning_alpha = 0,
    weather_lightning_flash = 0,
    weather_lightning_timer = nil,
    weather_lightning_life = 0,
    weather_lightning_max_life = 0,
    weather_lightning_last_x = nil,
    weather_lightning_points = nil,

    -- Menu appearance popup near the profile/avatar.
    menu_settings_open = false,
    menu_settings_anim = 0,
    menu_settings_last_t = nil,

    -- Neverlose-style active keybind window.
    keybinds_panel_anim = 0,
    keybinds_panel_last_t = nil,
    keybinds_item_anim = {},
    keybinds_item_last_t = {},

    -- Hotkeys panel dragging.
    keybinds_panel_dragging = false,
    keybinds_panel_drag_off_x = 0,
    keybinds_panel_drag_off_y = 0,
    keybinds_panel_prev_lmb = false,

    gear_hover_anim = 0,
    gear_hover_last_t = nil,

    avatar_hover_anim = 0,

    -- Clickable profile-avatar editor.
    avatar_editor_open = false,
    avatar_editor_candidate_handle = nil,
    avatar_editor_candidate_path = nil,
    avatar_editor_status = "",
    avatar_editor_original_size = 38,
    avatar_editor_frame_clicked = false,

    avatar_editor_dragging = false,
    avatar_editor_drag_start_mx = 0,
    avatar_editor_drag_start_my = 0,
    avatar_editor_drag_start_pan_x = 0,
    avatar_editor_drag_start_pan_y = 0,

    avatar_editor_original_zoom = 1,
    avatar_editor_original_pan_x = 0,
    avatar_editor_original_pan_y = 0,

    -- Invisible Fallen-lua triple-click gesture.
    secret_unlocked = false,
    secret_brand_clicks = 0,
    secret_brand_last_click = 0,

    menu_scale_dropdown_open = false,
    menu_scale_dropdown_anim = 0,
    menu_scale_dropdown_last_t = nil,

    menu_type_dropdown_open = false,
    menu_type_dropdown_anim = 0,
    menu_type_dropdown_last_t = nil,
}

-- =========================================================
-- Live Roblox profile (bottom-left user card)
-- =========================================================
--
-- Username is read directly from the local Roblox player.
-- Avatar uses the official Roblox thumbnail endpoint:
--   local UserId -> thumbnails API JSON -> CDN image -> Drawing.LoadImage.
--
-- HTTP is started in the runtime thread API when available so the menu
-- itself does not freeze while the thumbnail request is running.
local PROFILE = {
    name = "Loading...",
    user_id = nil,
    avatar = nil,
    avatar_started = false,
    avatar_done = false,
    avatar_failed = false,
    worker_id = nil,
    last_scan = -100,
}

-- Keep selection persistence outside the avatar image-only folder.
local FALLEN_AVATAR_STATE_FILE =
    "C:\\blueberry\\scripts\\fallen_avatar_source.cfg"

_G.FALLEN_CUSTOM_AVATAR =
    _G.FALLEN_CUSTOM_AVATAR
    or {
        handle = nil,
        path = nil,
        tried = false,
        folder_ready = false,
    }

function FALLEN_CUSTOM_AVATAR_ENSURE_FOLDER()
    if _G.FALLEN_CUSTOM_AVATAR.folder_ready then return end
    _G.FALLEN_CUSTOM_AVATAR.folder_ready = true
    -- Do not create PUT_AVATAR_HERE.txt (or any other marker file).
    -- On builds allowing os.execute, create an empty directory directly.
    if os and type(os.execute) == "function" then
        pcall(
            os.execute,
            'cmd.exe /c if not exist "C:\\blueberry\\scripts\\avatar" mkdir "C:\\blueberry\\scripts\\avatar"'
        )
    end
end

function FALLEN_CUSTOM_AVATAR_FIND_PATH()
    FALLEN_CUSTOM_AVATAR_ENSURE_FOLDER()

    if type(exists_file) ~= "function" then
        return nil
    end

    local base =
        "C:\\blueberry\\scripts\\avatar\\"

    -- The editor now keeps the original image and applies the crop
    -- directly through DrawImage UV coordinates. Old generated circle files
    -- are intentionally ignored here.

    -- A path chosen from the in-menu avatar editor has priority.
    local selected_path_files = {
        FALLEN_AVATAR_STATE_FILE,
        base .. "SELECTED_PATH.txt", -- v137 migration, read-only
    }

    if type(read_file) == "function" then
        for _, selected_path_file in ipairs(selected_path_files) do
        local ok_saved, saved_path =
            pcall(
                read_file,
                selected_path_file
            )

        if ok_saved
            and type(saved_path) == "string"
        then
            saved_path =
                string.gsub(
                    saved_path,
                    "[\r\n]+",
                    ""
                )

            saved_path =
                string.gsub(
                    saved_path,
                    '^%s*"',
                    ""
                )

            saved_path =
                string.gsub(
                    saved_path,
                    '"%s*$',
                    ""
                )

            if saved_path ~= "" then
                local path_ok = true

                if type(exists_file) == "function" then
                    local ok_exists, exists =
                        pcall(
                            exists_file,
                            saved_path
                        )

                    path_ok =
                        ok_exists
                        and exists == true
                end

                if path_ok then
                    if selected_path_file ~= FALLEN_AVATAR_STATE_FILE
                        and type(write_file) == "function"
                    then
                        pcall(write_file, FALLEN_AVATAR_STATE_FILE, saved_path)
                    end
                    return saved_path
                end
            end
        end
        end
    end

    local names = {
        "avatar.png",
        "avatar.jpg",
        "avatar.jpeg",
        "avatar.bmp",
        "avatar.gif",
        "avatar.tga",
        "profile.png",
        "profile.jpg",
        "pfp.png",
        "pfp.jpg",
        "image.png",
        "image.jpg",
    }

    for _, name in ipairs(names) do
        local path =
            base .. name

        local ok, exists =
            pcall(
                exists_file,
                path
            )

        if ok and exists then
            return path
        end
    end

    return nil
end

function FALLEN_CUSTOM_AVATAR_LOAD()
    FALLEN_CUSTOM_AVATAR_ENSURE_FOLDER()

    if _G.FALLEN_CUSTOM_AVATAR.handle then
        return _G.FALLEN_CUSTOM_AVATAR.handle
    end

    if _G.FALLEN_CUSTOM_AVATAR.tried then
        return nil
    end

    _G.FALLEN_CUSTOM_AVATAR.tried = true

    local path =
        FALLEN_CUSTOM_AVATAR_FIND_PATH()

    if not path then
        return nil
    end

    local handle = nil

    pcall(function()
        if Drawing
            and type(Drawing.LoadImageFromFile) == "function"
        then
            handle =
                Drawing.LoadImageFromFile(
                    path
                )
        elseif type(LoadImage) == "function" then
            handle =
                LoadImage(
                    path
                )
        end
    end)

    if handle then
        _G.FALLEN_CUSTOM_AVATAR.handle = handle
        _G.FALLEN_CUSTOM_AVATAR.path = path
    end

    return handle
end

FALLEN_CUSTOM_AVATAR_ENSURE_FOLDER()

local function local_profile()
    local username = nil
    local user_id = nil

    -- Fast cached player API first.
    if players and type(players.get_local) == "function" then
        local ok, me = pcall(players.get_local)
        if ok and type(me) == "table" then
            username = me.name or me.display_name
            user_id = tonumber(me.user_id or me.userid or me.UserId)
        end
    end

    -- Full Instance API fallback / authoritative UserId.
    if rbx and type(rbx.local_player) == "function" then
        local ok, lp = pcall(rbx.local_player)
        if ok and lp then
            if not username then
                pcall(function()
                    username = lp:get_name()
                end)
            end

            if not user_id then
                pcall(function()
                    user_id = tonumber(lp:user_id())
                end)
            end
        end
    end

    if username ~= nil then
        username = tostring(username)
    end

    return username, user_id
end

local function fetch_avatar_once()
    if PROFILE.avatar_done or PROFILE.avatar_failed then
        return
    end

    -- Local custom avatar always wins over the Roblox thumbnail.
    local custom =
        FALLEN_CUSTOM_AVATAR_LOAD()

    if custom then
        PROFILE.avatar = custom
        PROFILE.avatar_done = true
        return
    end

    local uid = tonumber(PROFILE.user_id)
    if not uid or uid <= 0 then
        return
    end

    if type(LoadImage) ~= "function"
        or type(DrawImage) ~= "function"
        or type(IsImageReady) ~= "function"
    then
        PROFILE.avatar_failed = true
        return
    end

    if not Http
        or type(Http.roblox_avatar_headshot_url) ~= "function"
        or type(Http.get) ~= "function"
        or not Json
        or type(Json.decode) ~= "function"
    then
        PROFILE.avatar_failed = true
        return
    end

    local ok, err = pcall(function()
        local api_url = Http.roblox_avatar_headshot_url(
            uid,
            "150x150",
            "Png",
            false
        )

        local http_ok, status, body = Http.get(
            api_url,
            { timeout_ms = 2200 }
        )

        if not http_ok or status ~= 200 then
            error("thumbnail HTTP " .. tostring(status))
        end

        local data, json_err = Json.decode(body)
        if not data then
            error(json_err or "thumbnail JSON decode failed")
        end

        local row = data.data and data.data[1]
        local image_url = row and row.imageUrl

        if type(image_url) ~= "string" or image_url == "" then
            error("thumbnail imageUrl missing")
        end

        PROFILE.avatar = LoadImage(image_url)

        if not PROFILE.avatar then
            error("Drawing.LoadImage failed")
        end

        PROFILE.avatar_done = true
    end)

    if not ok then
        PROFILE.avatar_failed = true
        warn(SYS .. "avatar: " .. tostring(err))
    end
end

local function start_avatar_worker()
    if PROFILE.avatar_started
        or PROFILE.avatar_done
        or PROFILE.avatar_failed
    then
        return
    end

    PROFILE.avatar_started = true

    local create = thread and (thread.create or thread.Create)
    local stop = thread and (thread.stop or thread.Stop)

    if type(create) == "function" then
        local worker_id = nil

        local function worker()
            if not PROFILE.avatar_done and not PROFILE.avatar_failed then
                fetch_avatar_once()
            end

            if (PROFILE.avatar_done or PROFILE.avatar_failed)
                and worker_id
                and type(stop) == "function"
            then
                pcall(stop, worker_id)
            end
        end

        local ok, id = pcall(create, worker, 250)
        if ok and id then
            worker_id = id
            PROFILE.worker_id = id
            return
        end
    end

    -- Fallback for API builds without thread.*.
    -- This happens only once.
    fetch_avatar_once()
end

local function update_profile()
    local now = tick()

    if PROFILE.user_id and PROFILE.name ~= "Loading..." then
        start_avatar_worker()
        return
    end

    if now - PROFILE.last_scan < 0.75 then
        return
    end
    PROFILE.last_scan = now

    local username, uid = local_profile()

    if username and username ~= "" then
        PROFILE.name = username
    end

    if uid and uid > 0 then
        PROFILE.user_id = uid
    end

    start_avatar_worker()
end

-- =========================================================
-- Helpers
-- =========================================================

-- Multiplies every menu primitive while opening/closing.
local MENU_RENDER_ALPHA = 1

MENU_UI_TRANSFORM_ACTIVE = false
MENU_UI_SCALE = 1
MENU_UI_ORIGIN_X = 0
MENU_UI_ORIGIN_Y = 0

function FALLEN_UI_X(x)
    if not MENU_UI_TRANSFORM_ACTIVE then return x end
    return MENU_UI_ORIGIN_X + (x - MENU_UI_ORIGIN_X) * MENU_UI_SCALE
end

function FALLEN_UI_Y(y)
    if not MENU_UI_TRANSFORM_ACTIVE then return y end
    return MENU_UI_ORIGIN_Y + (y - MENU_UI_ORIGIN_Y) * MENU_UI_SCALE
end

function FALLEN_UI_LEN(v)
    if not MENU_UI_TRANSFORM_ACTIVE then return v end
    return v * MENU_UI_SCALE
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- Shared pixel snap helper.
-- Must be declared BEFORE both menu and loader render callbacks.
local function snap(v)
    return math.floor((tonumber(v) or 0) + 0.5)
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function ease_out_cubic(t)
    t = clamp(t, 0, 1)
    local u = 1 - t
    return 1 - u * u * u
end

local function ease_in_out_cubic(t)
    t = clamp(t, 0, 1)

    if t < 0.5 then
        return 4 * t * t * t
    end

    local u = -2 * t + 2
    return 1 - (u * u * u) / 2
end

local function exp_chase(current, target, speed, dt)
    dt = clamp(tonumber(dt) or 0, 0, 0.05)
    local a = 1 - math.exp(-(tonumber(speed) or 12) * dt)
    return current + (target - current) * a
end

local function alpha(c, a)
    return { c[1], c[2], c[3], (c[4] or 1) * (a or 1) }
end

local function mix_color(a, b, t)
    t = clamp(t or 0, 0, 1)
    return {
        lerp(a[1], b[1], t),
        lerp(a[2], b[2], t),
        lerp(a[3], b[3], t),
        lerp(a[4] or 1, b[4] or 1, t),
    }
end

local function fill(x, y, w, h, c)
    if w <= 0 or h <= 0 then return end

    local tx = FALLEN_UI_X(x)
    local ty = FALLEN_UI_Y(y)
    local tw = FALLEN_UI_LEN(w)
    local th = FALLEN_UI_LEN(h)

    DrawBoxFilled(
        tx, ty, tx + tw, ty + th,
        c[1], c[2], c[3],
        (c[4] or 1) * MENU_RENDER_ALPHA
    )
end

local function line(x1, y1, x2, y2, c, thickness)
    DrawLine(
        FALLEN_UI_X(x1),
        FALLEN_UI_Y(y1),
        FALLEN_UI_X(x2),
        FALLEN_UI_Y(y2),
        c[1], c[2], c[3],
        (c[4] or 1) * MENU_RENDER_ALPHA,
        FALLEN_UI_LEN(thickness or 1)
    )
end

local function circle_fill(cx, cy, r, c)
    DrawCircleFilled(
        FALLEN_UI_X(cx),
        FALLEN_UI_Y(cy),
        FALLEN_UI_LEN(r),
        c[1], c[2], c[3],
        (c[4] or 1) * MENU_RENDER_ALPHA
    )
end

local function circle(cx, cy, r, c, thickness)
    if type(DrawCircle) == "function" then
        DrawCircle(
            FALLEN_UI_X(cx),
            FALLEN_UI_Y(cy),
            FALLEN_UI_LEN(r),
            c[1], c[2], c[3],
            (c[4] or 1) * MENU_RENDER_ALPHA,
            FALLEN_UI_LEN(thickness or 1)
        )
    end
end

-- Fast rounded rectangle for fully opaque colors.
-- Overlap is harmless here because alpha=1.
local function rounded_fill_opaque(x, y, w, h, r, c)
    fill(x + r, y, w - r * 2, h, c)
    fill(x, y + r, w, h - r * 2, c)

    circle_fill(x + r,     y + r,     r, c)
    circle_fill(x + w - r, y + r,     r, c)
    circle_fill(x + r,     y + h - r, r, c)
    circle_fill(x + w - r, y + h - r, r, c)
end

-- Alpha-safe rounded rectangle.
--
-- The old version built transparent rounded rectangles from overlapping
-- rectangles + circles. Alpha blending made those overlaps visibly darker,
-- which caused the black "spots" around the curved transitions.
--
-- This version decomposes the shape into NON-OVERLAPPING pieces:
--   1) one center rectangle
--   2) two side rectangles
--   3) thin quarter-circle strips only in the four corner regions
--
-- That removes the dark seams while keeping genuine rounded corners.
local function rounded_fill_alpha_safe(x, y, w, h, r, c)
    fill(x + r, y, w - r * 2, h, c)

    local middle_h = h - r * 2
    if middle_h > 0 then
        fill(x,         y + r, r, middle_h, c)
        fill(x + w - r, y + r, r, middle_h, c)
    end

    local rr = r * r

    for i = 0, r - 1 do
        -- Sample at the center of the pixel strip for a smoother curve.
        local top_dy = (i + 0.5) - r
        local top_dx = math.sqrt(math.max(0, rr - top_dy * top_dy))

        local bot_dy = i + 0.5
        local bot_dx = math.sqrt(math.max(0, rr - bot_dy * bot_dy))

        if top_dx > 0 then
            -- Top-left / top-right quarter strips.
            fill(x + r - top_dx, y + i, top_dx, 1, c)
            fill(x + w - r,      y + i, top_dx, 1, c)
        end

        if bot_dx > 0 then
            local by = y + h - r + i

            -- Bottom-left / bottom-right quarter strips.
            fill(x + r - bot_dx, by, bot_dx, 1, c)
            fill(x + w - r,      by, bot_dx, 1, c)
        end
    end
end


-- Left-rounded / right-square panel with NO overlapping primitives.
local function rounded_left_fill(x, y, w, h, r, c)
    r = math.floor(clamp(r or 0, 0, math.min(w, h) * 0.5))

    if r <= 0 then
        fill(x, y, w, h, c)
        return
    end

    -- Everything from the tangent point to the right edge is one rectangle.
    fill(x + r, y, w - r, h, c)

    local middle_h = h - r * 2
    if middle_h > 0 then
        fill(x, y + r, r, middle_h, c)
    end

    local rr = r * r

    for i = 0, r - 1 do
        local top_dy = (i + 0.5) - r
        local top_dx = math.sqrt(math.max(0, rr - top_dy * top_dy))

        local bot_dy = i + 0.5
        local bot_dx = math.sqrt(math.max(0, rr - bot_dy * bot_dy))

        if top_dx > 0 then
            fill(x + r - top_dx, y + i, top_dx, 1, c)
        end

        if bot_dx > 0 then
            fill(x + r - bot_dx, y + h - r + i, bot_dx, 1, c)
        end
    end
end

-- Left-square / right-rounded panel with NO overlapping primitives.
local function rounded_right_fill(x, y, w, h, r, c)
    r = math.floor(clamp(r or 0, 0, math.min(w, h) * 0.5))

    if r <= 0 then
        fill(x, y, w, h, c)
        return
    end

    fill(x, y, w - r, h, c)

    local middle_h = h - r * 2
    if middle_h > 0 then
        fill(x + w - r, y + r, r, middle_h, c)
    end

    local rr = r * r

    for i = 0, r - 1 do
        local top_dy = (i + 0.5) - r
        local top_dx = math.sqrt(math.max(0, rr - top_dy * top_dy))

        local bot_dy = i + 0.5
        local bot_dx = math.sqrt(math.max(0, rr - bot_dy * bot_dy))

        if top_dx > 0 then
            fill(x + w - r, y + i, top_dx, 1, c)
        end

        if bot_dx > 0 then
            fill(x + w - r, y + h - r + i, bot_dx, 1, c)
        end
    end
end

local function smooth01(v)
    v = clamp(v, 0, 1)
    return v * v * (3 - 2 * v)
end

-- Stable rounded geometry for the entire lifetime of an animation.
-- The previous implementation switched from scanline corners to overlapping
-- circles at alpha ~= 1. This changed the visible contour on tab switches,
-- and caused seams during fades. Use one NON-OVERLAPPING contour throughout.
local function rounded_fill(x, y, w, h, r, c)
    if w <= 0 or h <= 0 then return end
    r = math.floor(clamp(r or 0, 0, math.min(w, h) * 0.5))
    if r <= 0 then
        fill(x, y, w, h, c)
    elseif (c[4] or 1) * MENU_RENDER_ALPHA >= 0.995 then
        rounded_fill_opaque(x, y, w, h, r, c)
    else
        rounded_fill_alpha_safe(x, y, w, h, r, c)
    end
end

-- Draw a rounded outline WITHOUT ever covering a faded border with an
-- extra faded fill. The previous < 0.995 check hid ALL borders during tab
-- transitions, so swatches visibly shrank when their 1px outline appeared.
--
-- The ring and its center are now disjoint (one alpha-blended pass per
-- pixel), including the rounded corners. No sudden border appearance, no
-- double-alpha blotches, and identical dimensions at every animation frame.
local function rounded_outline(x, y, w, h, r, c, thickness, inner_color)
    if w <= 0 or h <= 0 then return end

    local t = math.max(1, math.floor(thickness or 1))
    r = math.floor(clamp(r or 0, 0, math.min(w, h) * 0.5))
    local inside = inner_color or C.content

    if w <= t * 2 or h <= t * 2 then
        rounded_fill(x, y, w, h, r, c)
        return
    end

    if r <= 0 then
        -- Rectangular outline, also without any overlapping alpha surfaces.
        fill(x, y, w, t, c)
        fill(x, y + h - t, w, t, c)
        fill(x, y + t, t, h - t * 2, c)
        fill(x + t, y + t, w - t * 2, h - t * 2, inside)
        fill(x + w - t, y + t, t, h - t * 2, c)
        return
    end

    -- The original UI uses 1px rims. Keep larger requested strokes valid
    -- without exceeding the rounded corner's radius.
    t = math.min(t, r)
    local inner_r = r - t
    local outer_rr = r * r
    local inner_rr = inner_r * inner_r

    -- A scanline has either a full rim or [left rim, inner, right rim].
    -- Every part shares exact boundaries with its neighbours.
    local function draw_band(by, left, right, inner_left, inner_right)
        if inner_left == nil then
            fill(left, by, right - left, 1, c)
        else
            fill(left, by, inner_left - left, 1, c)
            fill(inner_left, by, inner_right - inner_left, 1, inside)
            fill(inner_right, by, right - inner_right, 1, c)
        end
    end

    for i = 0, r - 1 do
        local dy = r - (i + 0.5)
        local dx = math.sqrt(math.max(0, outer_rr - dy * dy))
        local left = x + r - dx
        local right = x + w - r + dx
        if i >= t and inner_r > 0 then
            local dx_in = math.sqrt(math.max(0, inner_rr - dy * dy))
            draw_band(y + i, left, right,
                x + r - dx_in, x + w - r + dx_in)
        else
            draw_band(y + i, left, right)
        end
    end

    local middle_h = h - r * 2
    if middle_h > 0 then
        fill(x, y + r, t, middle_h, c)
        fill(x + t, y + r, w - t * 2, middle_h, inside)
        fill(x + w - t, y + r, t, middle_h, c)
    end

    for i = 0, r - 1 do
        local dy = i + 0.5
        local dx = math.sqrt(math.max(0, outer_rr - dy * dy))
        local left = x + r - dx
        local right = x + w - r + dx
        local by = y + h - r + i
        if i < inner_r and inner_r > 0 then
            local dx_in = math.sqrt(math.max(0, inner_rr - dy * dy))
            draw_band(by, left, right,
                x + r - dx_in, x + w - r + dx_in)
        else
            draw_band(by, left, right)
        end
    end
end

local function text(x, y, s, c)
    local sx =
        FALLEN_UI_X(x)

    local sy =
        FALLEN_UI_Y(y)

    local alpha_value =
        (c[4] or 1)
        * MENU_RENDER_ALPHA

    local hover_grow =
        clamp(
            tonumber(c[5]) or 0,
            0,
            1
        )

    -- DrawText has a fixed font size in this API. Four very small animated
    -- edge passes create a smooth ~half-pixel visual enlargement on hover.
    if hover_grow > 0.01 then
        local spread =
            FALLEN_UI_LEN(
                0.55 * hover_grow
            )

        local edge_alpha =
            alpha_value
            * 0.34
            * hover_grow

        DrawText(
            sx - spread,
            sy,
            tostring(s),
            c[1], c[2], c[3],
            edge_alpha
        )

        DrawText(
            sx + spread,
            sy,
            tostring(s),
            c[1], c[2], c[3],
            edge_alpha
        )

        DrawText(
            sx,
            sy - spread,
            tostring(s),
            c[1], c[2], c[3],
            edge_alpha
        )

        DrawText(
            sx,
            sy + spread,
            tostring(s),
            c[1], c[2], c[3],
            edge_alpha
        )
    end

    DrawText(
        sx,
        sy,
        tostring(s),
        c[1], c[2], c[3],
        alpha_value
    )
end

local function centered_text(cx, y, s, c)
    if type(DrawTextWithOutline) == "function" then
        DrawTextWithOutline(
            FALLEN_UI_X(cx),
            FALLEN_UI_Y(y),
            tostring(s),
            c[1], c[2], c[3],
            (c[4] or 1) * MENU_RENDER_ALPHA,
            0, 0, 0, 0
        )
    else
        text(cx - #tostring(s) * 3.4, y, s, c)
    end
end



local function screen_size()
    if type(ScreenSize) == "function" then
        local ok, d = pcall(ScreenSize)
        if ok and d then
            local w = d.Width or d.X or d.x
            local h = d.Height or d.Y or d.y
            if type(w) == "number" and type(h) == "number" then
                return w, h
            end
        end
    end

    if rbx and type(rbx.screen_dim) == "function" then
        local ok, d = pcall(rbx.screen_dim)
        if ok and d then
            local w = d.Width or d.X or d.x
            local h = d.Height or d.Y or d.y
            if type(w) == "number" and type(h) == "number" then
                return w, h
            end
        end
    end

    return 1920, 1080
end

local function key_down(vk)
    local is_mouse_vk = vk == 0x01 or vk == 0x02 or vk == 0x04 or vk == 0x05 or vk == 0x06
    if input then
        if is_mouse_vk then
            local mfn = input.is_mouse_down or input.IsMouseDown
            if type(mfn) == "function" then
                local ok, v = pcall(mfn, vk)
                if ok and (v == true or (type(v) == "number" and v ~= 0)) then return true end
            end
        end
        local fn = input.is_key_down or input.IsKeyDown
        if type(fn) == "function" then
            local ok, v = pcall(fn, vk)
            if ok and (v == true or (type(v) == "number" and v ~= 0)) then return true end
        end
    end

    if Windows and type(Windows.IsKeyPressed) == "function" then
        local ok, v = pcall(Windows.IsKeyPressed, vk)
        if ok and (v == true or (type(v) == "number" and v ~= 0)) then return true end
    end

    if utility then
        local fn = utility.key_down or utility.KeyDown
        if type(fn) == "function" then
            local ok, v = pcall(fn, vk)
            if ok and (v == true or (type(v) == "number" and v ~= 0)) then return true end
        end
    end

    return false
end


local numeric_stop

local function aim_vk_name(vk)
    vk = tonumber(vk) or 0

    local names = {
        [0x00] = "None",
        [0x01] = "Mouse1",
        [0x02] = "Mouse2",
        [0x04] = "Mouse3",
        [0x05] = "Mouse4",
        [0x06] = "Mouse5",
        [0x08] = "Backspace",
        [0x09] = "Tab",
        [0x0D] = "Enter",
        [0x10] = "Shift",
        [0x11] = "Ctrl",
        [0x12] = "Alt",
        [0x1B] = "Esc",
        [0x20] = "Space",
        [0x25] = "Left",
        [0x26] = "Up",
        [0x27] = "Right",
        [0x28] = "Down",
        [0x2D] = "Insert",
        [0x2E] = "Delete",
        [0xA0] = "LShift",
        [0xA1] = "RShift",
        [0xA2] = "LCtrl",
        [0xA3] = "RCtrl",
        [0xA4] = "LAlt",
        [0xA5] = "RAlt",
    }

    if names[vk] then return names[vk] end
    if vk >= 0x30 and vk <= 0x39 then return string.char(vk) end
    if vk >= 0x41 and vk <= 0x5A then return string.char(vk) end
    if vk >= 0x70 and vk <= 0x7B then return "F" .. tostring(vk - 0x6F) end
    if vk <= 0 then return "None" end
    return "VK " .. tostring(vk)
end

local function aim_bind_cancel()
    A.aim_bind_listening = false
    A.aim_bind_wait_release = false
    A.aim_bind_prev = {}
end

local function aim_bind_start()
    if numeric_stop then numeric_stop(true) end
    A.aim_bind_listening = true
    A.aim_bind_wait_release = true
    A.aim_bind_prev = {}
end

local function aim_bind_poll()
    if not A.aim_bind_listening then return end

    -- Do not bind the click that opened the capture.
    if A.aim_bind_wait_release then
        if not key_down(VK_LBUTTON) and not key_down(VK_RBUTTON) then
            A.aim_bind_wait_release = false
            A.aim_bind_prev = {}
            for vk = 1, 255 do
                A.aim_bind_prev[vk] = key_down(vk)
            end
        end
        return
    end

    for vk = 1, 255 do
        local down = key_down(vk)
        local was = A.aim_bind_prev[vk] == true

        if down and not was then
            if vk == 0x1B then
                aim_bind_cancel()
                return
            end

            if vk == 0x08 or vk == 0x2E then
                S.aim_hold_key = 0
                A.bind_latch_aim = false
                A.bind_prev_aim = false
                aim_bind_cancel()
                return
            end

            S.aim_hold_key = vk
            A.bind_latch_aim = false
            A.bind_prev_aim = true
            aim_bind_cancel()
            return
        end

        A.aim_bind_prev[vk] = down
    end
end


function FALLEN_SILENT_BIND_CANCEL()
    A.silent_bind_listening =
        false

    A.silent_bind_wait_release =
        false

    A.silent_bind_prev =
        {}
end


function FALLEN_SILENT_BIND_START()
    if numeric_stop then
        numeric_stop(true)
    end

    A.silent_part_dropdown_open =
        false

    A.silent_bind_listening =
        true

    A.silent_bind_wait_release =
        true

    A.silent_bind_prev =
        {}
end


function FALLEN_SILENT_BIND_POLL()
    if not A.silent_bind_listening then
        return
    end

    -- Ignore the Mouse1 press that opened the key capture.
    if A.silent_bind_wait_release then
        if not key_down(VK_LBUTTON)
            and not key_down(VK_RBUTTON)
        then
            A.silent_bind_wait_release =
                false

            A.silent_bind_prev =
                {}

            for vk = 1, 255 do
                A.silent_bind_prev[vk] =
                    key_down(vk)
            end
        end

        return
    end

    for vk = 1, 255 do
        local down =
            key_down(vk)

        local was =
            A.silent_bind_prev[vk]
            == true

        if down
            and not was
        then
            -- Esc = cancel capture.
            if vk == 0x1B then
                FALLEN_SILENT_BIND_CANCEL()
                return
            end

            -- Backspace/Delete = clear bind.
            if vk == 0x08
                or vk == 0x2E
            then
                S.silent_key =
                    0
                A.bind_latch_silent = false
                A.bind_prev_silent = false

                pcall(function()
                    if cheat
                        and cheat.silent_aim
                    then
                        cheat.silent_aim.key =
                            0
                    end
                end)

                FALLEN_SILENT_BIND_CANCEL()
                return
            end

            S.silent_key =
                vk
            A.bind_latch_silent = false
            A.bind_prev_silent = true

            -- Keybind picker does exactly one live action:
            -- change the Silent Aim key in the stock cheat.
            pcall(function()
                if cheat
                    and cheat.silent_aim
                then
                    cheat.silent_aim.key =
                        vk
                end
            end)

            FALLEN_SILENT_BIND_CANCEL()
            return
        end

        A.silent_bind_prev[vk] =
            down
    end
end


-- One binding engine powers Aimbot and Silent Aim. Modes persist in configs.
local function FALLEN_BIND_ACTIVE(which)
    local aim_bind = which == "aim"
    local vk = math.floor(tonumber(S[aim_bind and "aim_hold_key" or "silent_key"]) or 0)
    local mode = tostring(S[aim_bind and "aim_bind_mode" or "silent_bind_mode"] or "Hold")
    local down = vk > 0 and key_down(vk) == true
    local previous = false
    local latch = false
    local listening = false
    if aim_bind then
        previous = A.bind_prev_aim == true
        latch = A.bind_latch_aim == true
        listening = A.aim_bind_listening == true
    else
        previous = A.bind_prev_silent == true
        latch = A.bind_latch_silent == true
        listening = A.silent_bind_listening == true
    end

    if mode == "Toggle" and vk > 0 then
        if down and not previous and not listening then
            latch = not latch
        end
    else
        latch = false
    end
    if aim_bind then
        A.bind_prev_aim = down
        A.bind_latch_aim = latch
    else
        A.bind_prev_silent = down
        A.bind_latch_silent = latch
    end
    if vk <= 0 or listening then return false end
    if mode == "Toggle" then return latch end
    return down
end

local function FALLEN_BIND_CONTEXT_OPEN(which, x, y)
    if A.bind_context == which then
        A.bind_context = nil
        A.bind_submenu_open = false
        return
    end
    A.bind_context = which
    A.bind_last_context = which
    A.bind_popup_x = x
    A.bind_popup_y = y
    A.bind_popup_anim = 0
    A.bind_submenu_anim = 0
    A.bind_submenu_open = false
    A.bind_mode_anim = S[which == "aim" and "aim_bind_mode" or "silent_bind_mode"] == "Toggle" and 1 or 0
    A.bind_popup_last_t = tick()
    aim_bind_cancel()
    FALLEN_SILENT_BIND_CANCEL()
    A.aim_settings_open = false
    A.silent_part_dropdown_open = false
    A.fov_settings_open = false
    A.silent_fov_settings_open = false
    numeric_stop(true)
end

local function FALLEN_BIND_CONTEXT_CLOSE()
    A.bind_context = nil
    A.bind_submenu_open = false
    aim_bind_cancel()
    FALLEN_SILENT_BIND_CANCEL()
end

-- The source reference uses a compact first menu and a right-hand editor.
-- No keybind chips remain inside the normal three-dot settings.


numeric_stop = function(commit)
    local n = A.numeric

    if not n or not n.active_key then
        return
    end

    if commit then
        local value = tonumber(n.buffer)

        if value ~= nil then
            value = clamp(value, n.minv, n.maxv)

            if n.fmt == "int" then
                value = math.floor(value + 0.5)
            end

            S[n.active_key] = value
            A.slider_target[n.active_key] = value
            A.slider_visual[n.active_key] = value

            if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function" then
                FALLEN_SILENT_UI_VALUE_CHANGED(
                    n.active_key,
                    value
                )
            end
        end
    elseif n.original ~= nil then
        S[n.active_key] = n.original
        A.slider_target[n.active_key] = n.original
        A.slider_visual[n.active_key] = n.original
    end

    n.active_key = nil
    n.buffer = ""
    n.replace_on_type = false
    n.original = nil
end

local function numeric_start(key, minv, maxv, fmt)
    local current = tonumber(S[key]) or minv

    A.numeric.active_key = key
    A.numeric.minv = minv
    A.numeric.maxv = maxv
    A.numeric.fmt = fmt or "int"
    A.numeric.original = current

    if A.numeric.fmt == "int" then
        A.numeric.buffer = tostring(math.floor(current + 0.5))
    else
        A.numeric.buffer = string.format("%.2f", current)
    end

    -- First typed character replaces the old value, like a selected input box.
    A.numeric.replace_on_type = true
    A.numeric.prev = {}
end

local function numeric_edge(vk)
    local down = key_down(vk)
    local prev = A.numeric.prev[vk] == true
    A.numeric.prev[vk] = down
    return down and not prev
end

local function numeric_apply_buffer()
    local n = A.numeric

    if not n.active_key then
        return
    end

    local value = tonumber(n.buffer)

    if value ~= nil then
        local clamped = clamp(value, n.minv, n.maxv)

        if n.fmt == "int" then
            clamped = math.floor(clamped + 0.5)
        end

        S[n.active_key] = clamped
        A.slider_target[n.active_key] = clamped

        if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function" then
            FALLEN_SILENT_UI_VALUE_CHANGED(
                n.active_key,
                clamped
            )
        end
    end
end

local function numeric_poll()
    local n = A.numeric

    if not n.active_key then
        return
    end

    -- Enter = accept, Escape = restore previous value.
    if numeric_edge(0x0D) then
        numeric_stop(true)
        return
    end

    if numeric_edge(0x1B) then
        numeric_stop(false)
        return
    end

    -- Backspace.
    if numeric_edge(0x08) then
        n.replace_on_type = false
        n.buffer = string.sub(n.buffer, 1, math.max(0, #n.buffer - 1))
        numeric_apply_buffer()
        return
    end

    -- Digits: top row + numpad.
    for digit = 0, 9 do
        local vk_top = 0x30 + digit
        local vk_num = 0x60 + digit

        if numeric_edge(vk_top) or numeric_edge(vk_num) then
            if n.replace_on_type then
                n.buffer = ""
                n.replace_on_type = false
            end

            n.buffer = n.buffer .. tostring(digit)
            numeric_apply_buffer()
            return
        end
    end

    -- Decimal separator for float sliders.
    if n.fmt ~= "int" then
        if numeric_edge(0xBE) or numeric_edge(0x6E) then
            if n.replace_on_type then
                n.buffer = "0"
                n.replace_on_type = false
            end

            if not string.find(n.buffer, ".", 1, true) then
                n.buffer = n.buffer .. "."
            end

            return
        end
    end
end


-- =========================================================
-- Fallen toast notifications (config/status)
-- =========================================================
local FALLEN_TOASTS = {}

local function fallen_toast(message, level)
    FALLEN_TOASTS[#FALLEN_TOASTS + 1] = {
        text = tostring(message),
        level = level or "normal",
        born = tick(),
        alpha = 0,
        yoff = 25,
    }
end

local function draw_fallen_toasts()
    if #FALLEN_TOASTS == 0 then return end

    local now = tick()
    local sw, sh = screen_size()

    for i = #FALLEN_TOASTS, 1, -1 do
        local t = FALLEN_TOASTS[i]
        local age = now - t.born

        if age > 3.2 then
            table.remove(FALLEN_TOASTS, i)
        else
            local appear = math.min(age / 0.25, 1)
            local fade = age > 2.6 and (1 - (age - 2.6) / 0.6) or 1
            local a = clamp(appear * fade, 0, 1)

            t.alpha = a

            local w = 220
            local h = 42
            local x = sw - w - 25
            local y = 35 + (i - 1) * 52 + (1 - appear) * 20

            local toast_glass = tostring(S.menu_type or "default"):lower() == "glass"
            local toast_bg = toast_glass
                and {0.055, 0.058, 0.067, 0.22 * a}
                or {0.055, 0.058, 0.067, 0.96 * a}
            local toast_border = toast_glass
                and {0.340, 0.450, 0.760, 0.12 * a}
                or {0.340, 0.450, 0.760, 0.35 * a}

            rounded_fill(
                x,
                y,
                w,
                h,
                10,
                toast_bg
            )

            rounded_outline(
                x,
                y,
                w,
                h,
                10,
                toast_border,
                1,
                toast_bg
            )

            local title = t.text
            text(
                x + 18,
                y + 14,
                title,
                {0.90, 0.92, 1.00, a}
            )
        end
    end
end

-- =========================================================
-- Config system
-- Named configs stored as flat files in the existing scripts folder.
-- =========================================================

FALLEN_CONFIGS = (function()

local CONFIG_PREFIX =
    "C:\\blueberry\\scripts\\fallen_lua_cfg_"

local CONFIG_INDEX =
    "C:\\blueberry\\scripts\\fallen_lua_cfg_index.txt"

local CONFIG = {
    list = {},
    loaded_name = nil,
}

local CONFIG_KEYS = {}

-- These are UI/navigation/runtime-state fields, not actual user settings.
-- Everything else in defaults that is bool/number/string is config-safe.
local CONFIG_EXCLUDE = {
    visible = true,
    tab = true,
    visuals_subtab = true,
    anim = true,
    menu_type = true, -- Fixed Default style, never saved or loaded.
}

for key, value in pairs(defaults) do
    local kind =
        type(value)

    if not CONFIG_EXCLUDE[key]
        and (
            kind == "boolean"
            or kind == "number"
            or kind == "string"
        )
    then
        CONFIG_KEYS[#CONFIG_KEYS + 1] = key
    end
end

table.sort(CONFIG_KEYS)

local function cfg_notify(message, level)
    fallen_toast(message, level or "normal")
    if type(notify) == "function" then
        pcall(
            notify,
            tostring(message),
            level or "normal"
        )
    else
        print(
            SYS
            .. tostring(message)
        )
    end
end

local function cfg_sanitize_name(name)
    name =
        tostring(
            name or ""
        )

    name =
        string.gsub(
            name,
            "^%s+",
            ""
        )

    name =
        string.gsub(
            name,
            "%s+$",
            ""
        )

    name =
        string.gsub(
            name,
            "%s+",
            "_"
        )

    name =
        string.gsub(
            name,
            "[^%w_%-]",
            ""
        )

    if name == "" then
        return nil
    end

    if #name > 35 then
        name =
            string.sub(
                name,
                1,
                35
            )
    end

    return name
end

local function cfg_path(name)
    return
        CONFIG_PREFIX
        .. tostring(name)
        .. ".cfg"
end

local function cfg_escape(value)
    local s =
        tostring(
            value or ""
        )

    s =
        string.gsub(
            s,
            "%%",
            "%%25"
        )

    s =
        string.gsub(
            s,
            "|",
            "%%7C"
        )

    s =
        string.gsub(
            s,
            "\r",
            ""
        )

    s =
        string.gsub(
            s,
            "\n",
            "%%0A"
        )

    return s
end

local function cfg_unescape(value)
    local s =
        tostring(
            value or ""
        )

    s =
        string.gsub(
            s,
            "%%0A",
            "\n"
        )

    s =
        string.gsub(
            s,
            "%%7C",
            "|"
        )

    s =
        string.gsub(
            s,
            "%%25",
            "%%"
        )

    return s
end

local function cfg_split(line_txt)
    local out = {}
    local start_at = 1

    line_txt =
        tostring(
            line_txt or ""
        )

    while true do
        local p =
            string.find(
                line_txt,
                "|",
                start_at,
                true
            )

        if not p then
            out[#out + 1] =
                string.sub(
                    line_txt,
                    start_at
                )

            break
        end

        out[#out + 1] =
            string.sub(
                line_txt,
                start_at,
                p - 1
            )

        start_at = p + 1
    end

    return out
end

local function cfg_write_index()
    if type(write_file) ~= "function" then
        return false
    end

    local ok, result =
        pcall(
            write_file,
            CONFIG_INDEX,
            table.concat(
                CONFIG.list,
                "\n"
            )
        )

    return
        ok
        and result ~= false
end

local function cfg_read_index()
    CONFIG.list = {}

    local data = nil

    if type(read_file) == "function" then
        local ok, result =
            pcall(
                read_file,
                CONFIG_INDEX
            )

        if ok then
            data = result
        end
    end

    local seen = {}

    if type(data) == "string"
        and data ~= ""
    then
        for line_txt in string.gmatch(
            data,
            "[^\r\n]+"
        ) do
            local name =
                cfg_sanitize_name(
                    line_txt
                )

            if name
                and not seen[name]
            then
                seen[name] = true
                CONFIG.list[#CONFIG.list + 1] = name
            end
        end
    end

    table.sort(CONFIG.list)
end

local function cfg_add_to_index(name)
    name =
        cfg_sanitize_name(
            name
        )

    if not name then
        return
    end

    for _, existing in ipairs(
        CONFIG.list
    ) do
        if existing == name then
            return
        end
    end

    CONFIG.list[#CONFIG.list + 1] = name
    table.sort(CONFIG.list)
    cfg_write_index()
end

local function cfg_serialize(snapshot)
    local source = snapshot or S
    local lines = {
        "FALLEN_LUA_CONFIG|2",
    }

    for _, key in ipairs(
        CONFIG_KEYS
    ) do
        local value =
            source[key]

        local kind =
            type(value)

        if kind == "boolean" then
            lines[#lines + 1] =
                "B|"
                .. cfg_escape(key)
                .. "|"
                .. (
                    value
                    and "1"
                    or "0"
                )

        elseif kind == "number" then
            lines[#lines + 1] =
                "N|"
                .. cfg_escape(key)
                .. "|"
                .. tostring(value)

        elseif kind == "string" then
            lines[#lines + 1] =
                "S|"
                .. cfg_escape(key)
                .. "|"
                .. cfg_escape(value)
        end
    end

    return
        table.concat(
            lines,
            "\n"
        )
end

local function cfg_save(name)
    name =
        cfg_sanitize_name(
            name
        )

    if not name then
        cfg_notify(
            "Enter config name",
            "warning"
        )
        return false
    end

    if type(write_file) ~= "function" then
        cfg_notify(
            "write_file unavailable",
            "error"
        )
        return false
    end

    local ok, result =
        pcall(
            write_file,
            cfg_path(name),
            cfg_serialize()
        )

    if not ok
        or result == false
    then
        cfg_notify(
            "Config save failed",
            "error"
        )
        return false
    end

    cfg_add_to_index(name)

    CONFIG.loaded_name = name
    A.config_selected = name
    A.config_input_buffer = name

    cfg_notify(
        "Config "
        .. name
        .. " saved",
        "success"
    )

    return true
end

local function cfg_apply_value(
    key,
    kind,
    raw
)
    local default_value =
        defaults[key]

    if default_value == nil
        or CONFIG_EXCLUDE[key]
    then
        return
    end

    local expected =
        type(default_value)

    if kind == "B"
        and expected == "boolean"
    then
        S[key] =
            raw == "1"
            or raw == "true"

    elseif kind == "N"
        and expected == "number"
    then
        local number =
            tonumber(raw)

        if number ~= nil then
            S[key] = number
        end

    elseif kind == "S"
        and expected == "string"
    then
        S[key] =
            cfg_unescape(
                raw
            )
    end
end

local function cfg_load(name)
    name =
        cfg_sanitize_name(
            name
        )

    if not name then
        cfg_notify(
            "Select config first",
            "warning"
        )
        return false
    end

    if type(read_file) ~= "function" then
        cfg_notify(
            "read_file unavailable",
            "error"
        )
        return false
    end

    local data = nil

    local ok, result =
        pcall(
            read_file,
            cfg_path(name)
        )

    if ok then
        data = result
    end

    if type(data) ~= "string"
        or data == ""
    then
        cfg_notify(
            "Config "
            .. name
            .. " not found",
            "warning"
        )
        return false
    end

    -- Start from defaults for every config-managed field. This keeps older
    -- configs predictable when new settings are introduced in later builds.
    for _, config_key in ipairs(
        CONFIG_KEYS
    ) do
        S[config_key] =
            defaults[config_key]
    end

    for line_txt in string.gmatch(
        data,
        "[^\r\n]+"
    ) do
        local p =
            cfg_split(
                line_txt
            )

        if p[1] == "B"
            or p[1] == "N"
            or p[1] == "S"
        then
            local key =
                cfg_unescape(
                    p[2] or ""
                )

            cfg_apply_value(
                key,
                p[1],
                p[3] or ""
            )
        end
    end

    -- The new master flag did not exist in old profiles. Use the
    -- previously saved strength so existing profiles keep their effect.
    if not string.find(data, "B|menu_glow_enabled|", 1, true) then
        S.menu_glow_enabled = (tonumber(S.menu_glow_strength) or 0) > 0
    end

    cfg_add_to_index(name)

    CONFIG.loaded_name = name
    A.config_selected = name
    A.config_input_buffer = name

    -- Force visual controls to resync to loaded values.
    A.toggles = {}
    A.slider_target = {}
    A.slider_visual = {}
    A.slider_knob = {}
    A.active_slider = nil

    numeric_stop(true)

    cfg_notify(
        "Config "
        .. name
        .. " loaded",
        "success"
    )

    return true
end

local function cfg_delete(name)
    name =
        cfg_sanitize_name(
            name
        )

    if not name then
        cfg_notify(
            "Select config first",
            "warning"
        )
        return false
    end

    local new_list = {}

    for _, existing in ipairs(
        CONFIG.list
    ) do
        if existing ~= name then
            new_list[#new_list + 1] = existing
        end
    end

    CONFIG.list = new_list
    cfg_write_index()

    -- This API exposes write_file/read_file but no required delete-file call.
    -- Clearing the file makes it non-loadable while the index removes it
    -- from the UI.
    if type(write_file) == "function" then
        pcall(
            write_file,
            cfg_path(name),
            ""
        )
    end

    if CONFIG.loaded_name == name then
        CONFIG.loaded_name = nil
    end

    if A.config_selected == name then
        A.config_selected = nil
    end

    if cfg_sanitize_name(A.config_input_buffer) == name then
        A.config_input_buffer = ""
    end

    cfg_notify(
        "Config "
        .. name
        .. " deleted",
        "success"
    )

    return true
end

cfg_read_index()

-- Presets popup operations: preserve the saved snapshot instead of loading
-- a profile into live settings just to rename/duplicate it.
local CFG_RECENT_INDEX = "C:\\blueberry\\scripts\\fallen_lua_recent_index.txt"
local CFG_CREATED_INDEX = "C:\\blueberry\\scripts\\fallen_lua_created_index.txt"
local RECENT_NAMES, CREATED_NAMES = {}, {}

local function cfg_read_names(path)
    if type(read_file) ~= "function" then return {} end
    local ok, raw = pcall(read_file, path)
    if not ok or type(raw) ~= "string" then return {} end
    local names, seen = {}, {}
    for entry in raw:gmatch("[^\r\n]+") do
        local name = cfg_sanitize_name(entry)
        if name and not seen[name] then
            names[#names+1] = name
            seen[name] = true
        end
    end
    return names
end

local function cfg_write_names(path, names)
    if type(write_file) == "function" then
        pcall(write_file, path, table.concat(names, "\n"))
    end
end

local function cfg_mark_created(name)
    for _, entry in ipairs(CREATED_NAMES) do
        if entry == name then return end
    end
    table.insert(CREATED_NAMES, 1, name)
    cfg_write_names(CFG_CREATED_INDEX, CREATED_NAMES)
end

local function cfg_mark_recent(name)
    local fresh = {name}
    for _, old in ipairs(RECENT_NAMES) do
        if old ~= name then fresh[#fresh+1] = old end
    end
    RECENT_NAMES = fresh
    cfg_write_names(CFG_RECENT_INDEX, RECENT_NAMES)
end

local function cfg_copy_saved(source, destination, is_rename)
    source, destination = cfg_sanitize_name(source), cfg_sanitize_name(destination)
    if not source or not destination then return false end
    if source == destination then return true end
    if type(read_file) ~= "function" or type(write_file) ~= "function" then return false end
    for _, name in ipairs(CONFIG.list) do
        if name == destination then
            cfg_notify("Preset name already exists", "warning")
            return false
        end
    end
    local ok, data = pcall(read_file, cfg_path(source))
    if not ok or type(data) ~= "string" or data == "" then return false end
    local wrote, result = pcall(write_file, cfg_path(destination), data)
    if not wrote or result == false then return false end
    cfg_add_to_index(destination)
    cfg_mark_recent(destination)
    if is_rename then
        for i, entry in ipairs(CREATED_NAMES) do
            if entry == source then CREATED_NAMES[i] = destination end
        end
        cfg_write_names(CFG_CREATED_INDEX, CREATED_NAMES)
    else
        cfg_mark_created(destination)
    end
    if is_rename then
        local keep = {}
        for _, name in ipairs(CONFIG.list) do
            if name ~= source then keep[#keep+1] = name end
        end
        CONFIG.list = keep
        cfg_write_index()
        pcall(write_file, cfg_path(source), "")
        if CONFIG.loaded_name == source then CONFIG.loaded_name = destination end
        if A.config_selected == source then A.config_selected = destination end
    end
    A.config_selected = destination
    A.config_input_buffer = destination
    return true
end

local function cfg_unique_name(base)
    base = cfg_sanitize_name(base) or "Unnamed"
    local taken = {}
    for _, name in ipairs(CONFIG.list) do taken[name] = true end
    if not taken[base] then return base end
    for i = 2, 999 do
        local suffix = "_" .. tostring(i)
        local candidate = base:sub(1, 35 - #suffix) .. suffix
        if not taken[candidate] then return candidate end
    end
    return nil
end

-- Versioned portable share codes for saved configs. Only deviations from
-- defaults are encoded; every config-backed boolean/number/string can be
-- restored, including colors and distances. No network or remote storage.
local CFG_SHARE_ALPHABET =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_~"
local CFG_SHARE_LOOKUP = {}
for i = 1, #CFG_SHARE_ALPHABET do
    CFG_SHARE_LOOKUP[CFG_SHARE_ALPHABET:sub(i,i)] = i - 1
end

local function cfg_share_b36(number)
    number = math.floor(number)
    local digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    local out = ""
    repeat
        local rem = number % 36
        out = digits:sub(rem + 1, rem + 1) .. out
        number = math.floor(number / 36)
    until number == 0
    return out
end

local function cfg_share_schema()
    local hash = 1
    for _, key in ipairs(CONFIG_KEYS) do
        local datum = key .. ":" .. type(defaults[key]) .. ";"
        for i = 1, #datum do
            hash = (hash * 33 + datum:byte(i)) % 2147483647
        end
    end
    return cfg_share_b36(hash)
end

local function cfg_share_checksum(bytes)
    local a, b = 1, 0
    for i = 1, #bytes do
        a = (a + bytes:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return cfg_share_b36(b * 65536 + a)
end

local function cfg_share_b64_encode(bytes)
    local pieces = {}
    for i = 1, #bytes, 3 do
        local a = bytes:byte(i) or 0
        local b = bytes:byte(i+1) or 0
        local c = bytes:byte(i+2) or 0
        local value = a*65536 + b*256 + c
        pieces[#pieces+1] = CFG_SHARE_ALPHABET:sub(
            math.floor(value / 262144) % 64 + 1,
            math.floor(value / 262144) % 64 + 1)
        pieces[#pieces+1] = CFG_SHARE_ALPHABET:sub(
            math.floor(value / 4096) % 64 + 1,
            math.floor(value / 4096) % 64 + 1)
        if i+1 <= #bytes then
            local idx = math.floor(value / 64) % 64 + 1
            pieces[#pieces+1] = CFG_SHARE_ALPHABET:sub(idx, idx)
        end
        if i+2 <= #bytes then
            local idx = value % 64 + 1
            pieces[#pieces+1] = CFG_SHARE_ALPHABET:sub(idx, idx)
        end
    end
    return table.concat(pieces)
end

local function cfg_share_b64_decode(encoded)
    if #encoded % 4 == 1 then return nil end
    local output = {}
    for i = 1, #encoded, 4 do
        local count = math.min(4, #encoded-i+1)
        if count < 2 then return nil end
        local a = CFG_SHARE_LOOKUP[encoded:sub(i,i)]
        local b = CFG_SHARE_LOOKUP[encoded:sub(i+1,i+1)]
        local c = count >= 3 and CFG_SHARE_LOOKUP[encoded:sub(i+2,i+2)] or 0
        local d = count >= 4 and CFG_SHARE_LOOKUP[encoded:sub(i+3,i+3)] or 0
        if a == nil or b == nil or c == nil or d == nil then
            return nil
        end
        local value = a*262144 + b*4096 + c*64 + d
        output[#output+1] = string.char(math.floor(value/65536)%256)
        if count >= 3 then
            output[#output+1] = string.char(math.floor(value/256)%256)
        end
        if count == 4 then
            output[#output+1] = string.char(value%256)
        end
    end
    return table.concat(output)
end

local function cfg_share_saved(name)
    name = cfg_sanitize_name(name)
    if not name then
        cfg_notify("Select a preset to share", "warning")
        return false
    end
    if type(read_file) ~= "function" then
        cfg_notify("read_file unavailable", "error")
        return false
    end
    local ok, data = pcall(read_file, cfg_path(name))
    if not ok or type(data) ~= "string" or
        data:sub(1, 19) ~= "FALLEN_LUA_CONFIG|2" then
        cfg_notify("Save the preset before sharing", "warning")
        return false
    end
    local saved = {}
    for row in data:gmatch("[^\r\n]+") do
        local parts = cfg_split(row)
        local key = cfg_unescape(parts[2] or "")
        local expected = type(defaults[key])
        if not CONFIG_EXCLUDE[key] then
            if parts[1] == "B" and expected == "boolean" then
                saved[key] = (parts[3] == "1" or parts[3] == "true")
            elseif parts[1] == "N" and expected == "number" then
                saved[key] = tonumber(parts[3])
            elseif parts[1] == "S" and expected == "string" then
                saved[key] = cfg_unescape(parts[3] or "")
            end
        end
    end
    local wire = cfg_share_b36(#name) .. ":" .. name
    for index, key in ipairs(CONFIG_KEYS) do
        local value = saved[key]
        if value ~= nil and value ~= defaults[key] then
            local raw
            if type(value) == "boolean" then
                raw = value and "1" or "0"
            else
                raw = tostring(value)
            end
            wire = wire .. cfg_share_b36(index) .. ":" ..
                cfg_share_b36(#raw) .. ":" .. raw
        end
    end
    if #wire > 180000 then
        cfg_notify("Preset is too large to share", "warning")
        return false
    end
    local encoded = cfg_share_b64_encode(wire)
    local groups = {}
    for i = 1, #encoded, 6 do
        groups[#groups+1] = encoded:sub(i, i+5)
    end
    local code = "FL1-" .. cfg_share_schema() .. "-" ..
        cfg_share_checksum(wire) .. "-" .. table.concat(groups, "-")
    if type(set_clipboard) ~= "function" then
        cfg_notify("Clipboard copy unavailable", "error")
        return false
    end
    local copied, result = pcall(set_clipboard, code)
    if not copied or result == false then
        cfg_notify("Couldn't copy share code", "error")
        return false
    end
    cfg_notify("Preset share code copied", "success")
    return true
end

local function cfg_share_read_field(wire, from)
    local stop = wire:find(":", from, true)
    if not stop or stop-from > 8 then return nil end
    local number = tonumber(wire:sub(from, stop-1), 36)
    if not number or number < 0 or number > 180000 then return nil end
    return number, stop+1
end

local function cfg_paste_shared()
    if type(get_clipboard) ~= "function" then
        cfg_notify("Clipboard paste unavailable", "error")
        return false
    end
    local ok, input = pcall(get_clipboard)
    if not ok or type(input) ~= "string" then
        cfg_notify("Clipboard is empty", "warning")
        return false
    end
    input = input:gsub("%s", "")
    if #input > 250000 then
        cfg_notify("Share code is too large", "warning")
        return false
    end
    local signature, checksum, encoded = input:match(
        "^FL1%-([%w]+)%-([%w]+)%-(.+)$")
    if not signature or signature ~= cfg_share_schema() then
        cfg_notify("Invalid code or different script version", "warning")
        return false
    end
    encoded = encoded:gsub("%-", "")
    local wire = cfg_share_b64_decode(encoded)
    if not wire or #wire > 180000 or
        cfg_share_checksum(wire) ~= checksum then
        cfg_notify("Share code is damaged", "warning")
        return false
    end
    local name_length, cursor = cfg_share_read_field(wire, 1)
    if not name_length or name_length == 0 or name_length > 35 or
        cursor+name_length-1 > #wire then
        cfg_notify("Invalid preset name in share code", "warning")
        return false
    end
    local name = cfg_sanitize_name(wire:sub(cursor, cursor+name_length-1))
    if not name then
        cfg_notify("Invalid preset name in share code", "warning")
        return false
    end
    cursor = cursor + name_length
    local snapshot, seen = {}, {}
    for _, key in ipairs(CONFIG_KEYS) do
        snapshot[key] = defaults[key]
    end
    while cursor <= #wire do
        local index, following = cfg_share_read_field(wire, cursor)
        if not index or index < 1 or index > #CONFIG_KEYS or seen[index] then
            cfg_notify("Invalid preset data", "warning")
            return false
        end
        seen[index] = true
        local length, value_start = cfg_share_read_field(wire, following)
        if not length or value_start+length-1 > #wire then
            cfg_notify("Invalid preset data", "warning")
            return false
        end
        local raw = wire:sub(value_start, value_start+length-1)
        cursor = value_start+length
        local key = CONFIG_KEYS[index]
        local kind = type(defaults[key])
        if kind == "boolean" then
            if raw ~= "1" and raw ~= "0" then return false end
            snapshot[key] = raw == "1"
        elseif kind == "number" then
            local value = tonumber(raw)
            if not value or value ~= value or value == math.huge or
                value == -math.huge then return false end
            snapshot[key] = value
        elseif kind == "string" then
            snapshot[key] = raw
        else
            return false
        end
    end
    if type(write_file) ~= "function" then
        cfg_notify("write_file unavailable", "error")
        return false
    end
    local fresh = cfg_unique_name(name)
    if not fresh then
        cfg_notify("Too many presets with this name", "warning")
        return false
    end
    local wrote, result = pcall(write_file, cfg_path(fresh), cfg_serialize(snapshot))
    if not wrote or result == false then
        cfg_notify("Could not import preset", "error")
        return false
    end
    cfg_add_to_index(fresh)
    cfg_mark_created(fresh)
    cfg_mark_recent(fresh)
    A.config_selected = fresh
    A.config_input_buffer = fresh
    A.config_list_scroll = 0
    A.config_search_query = ""
    cfg_notify("Imported preset: " .. fresh, "success")
    return true
end

local function cfg_delete_preset(name)
    -- No recycle bin: delete the selected preset directly.
    return cfg_delete(name)
end

RECENT_NAMES = cfg_read_names(CFG_RECENT_INDEX)
CREATED_NAMES = cfg_read_names(CFG_CREATED_INDEX)

local function config_input_edge(vk)
    local down =
        key_down(vk)

    local prev =
        A.config_key_prev[vk] == true

    A.config_key_prev[vk] = down

    return
        down
        and not prev
end

local function config_input_focus(enable, mode)
    A.config_input_focus = enable == true
    if enable then
        A.config_input_mode = mode or "rename"
    else
        A.config_input_mode = nil
    end
    A.config_key_prev = {}

    if A.config_input_focus then
        numeric_stop(true)
        aim_bind_cancel()
    end
end

local function config_input_poll()
    if not A.config_input_focus then return end
    local mode = A.config_input_mode or "rename"
    local field = mode == "search" and "config_search_query" or "config_input_buffer"

    if config_input_edge(0x1B) then
        A.config_commit_pending = false
        A.config_edit_name = nil
        config_input_focus(false)
        return
    end

    if config_input_edge(0x0D) then
        if mode == "rename" then
            A.config_commit_pending = true
        end
        config_input_focus(false)
        return
    end

    if config_input_edge(0x08) then
        local buf = A[field] or ""
        A[field] = buf:sub(1, math.max(0, #buf - 1))
        return
    end

    if #(A[field] or "") >= (mode == "search" and 26 or 35) then
        return
    end

    local shift =
        key_down(0x10)
        or key_down(0xA0)
        or key_down(0xA1)

    -- A-Z
    for vk = 0x41, 0x5A do
        if config_input_edge(vk) then
            local ch =
                string.char(vk)

            if not shift then
                ch =
                    string.lower(
                        ch
                    )
            end

            A[field] = (A[field] or "") .. ch

            return
        end
    end

    -- 0-9
    for digit = 0, 9 do
        if config_input_edge(0x30 + digit)
            or config_input_edge(0x60 + digit)
        then
            A[field] = (A[field] or "") .. tostring(digit)

            return
        end
    end

    -- Space.
    if config_input_edge(0x20) then
        A[field] = (A[field] or "") .. " "

        return
    end

    -- Minus / underscore.
    if config_input_edge(0xBD)
        or config_input_edge(0x6D)
    then
        A[field] = (A[field] or "") .. (
                shift
                and "_"
                or "-"
            )

        return
    end
end

return {
    CONFIG = CONFIG,
    save = function(name)
        local sanitized = cfg_sanitize_name(name)
        local existing = false
        for _, entry in ipairs(CONFIG.list) do
            if entry == sanitized then existing = true break end
        end
        local ok = cfg_save(name)
        if ok then
            if not existing then cfg_mark_created(sanitized) end
            cfg_mark_recent(sanitized)
        end
        return ok
    end,
    load = cfg_load,
    share = cfg_share_saved,
    paste = cfg_paste_shared,
    delete = cfg_delete_preset,
    rename = function(old_name, new_name)
        return cfg_copy_saved(old_name, new_name, true)
    end,
    duplicate = function(name)
        local fresh = cfg_unique_name((name or "Preset") .. "_copy")
        if fresh then return cfg_copy_saved(name, fresh, false) end
        return false
    end,
    recent = function() return RECENT_NAMES end,
    created = function() return CREATED_NAMES end,
    refresh = cfg_read_index,
    input_focus = config_input_focus,
    input_poll = config_input_poll,
    sanitize = cfg_sanitize_name,
}

end)()

local function mouse_pos()
    local a, b = nil, nil

    if utility then
        local fn = utility.get_mouse_pos or utility.GetMousePos
        if type(fn) == "function" then
            local ok
            ok, a, b = pcall(fn)
            if not ok then a, b = nil, nil end
        end
    end

    if a == nil and input then
        local fn = input.get_mouse_pos or input.get_mouse_position or input.GetMousePosition
        if type(fn) == "function" then
            local ok
            ok, a, b = pcall(fn)
            if not ok then a, b = nil, nil end
        end
    end

    if type(a) == "table" then
        local tbl = a
        a = tonumber(tbl.X or tbl.x or tbl[1]) or 0
        b = tonumber(tbl.Y or tbl.y or tbl[2]) or 0
    elseif type(a) == "number" and type(b) == "number" then
        -- already valid
    elseif Windows and type(Windows.GetMousePos) == "function" then
        local ok, m = pcall(Windows.GetMousePos)
        if ok and m then
            a = tonumber(m.X or m.x) or 0
            b = tonumber(m.Y or m.y) or 0
        end
    end

    a = tonumber(a) or 0
    b = tonumber(b) or 0

    return a, b
end

local function hover(mx, my, x, y, w, h)
    -- Hitboxes use the same scaled screen rectangle as the renderer.
    local hx = FALLEN_UI_X(x)
    local hy = FALLEN_UI_Y(y)
    local hw = FALLEN_UI_LEN(w)
    local hh = FALLEN_UI_LEN(h)

    return mx >= hx
        and my >= hy
        and mx <= hx + hw
        and my <= hy + hh
end

-- =========================================================
-- Small line icons
-- =========================================================

function FALLEN_ICON_SECRET(x, y, c)
    -- Small lock/keyhole icon. Pure line geometry keeps Gradient mode clean.
    local cx = x + 8
    local top = y + 2

    -- Shackle.
    line(cx - 4, top + 5, cx - 4, top + 3, c, 1.1)
    line(cx - 4, top + 3, cx - 2, top + 1, c, 1.1)
    line(cx - 2, top + 1, cx + 2, top + 1, c, 1.1)
    line(cx + 2, top + 1, cx + 4, top + 3, c, 1.1)
    line(cx + 4, top + 3, cx + 4, top + 5, c, 1.1)

    -- Lock body.
    line(cx - 5, top + 5, cx + 5, top + 5, c, 1.1)
    line(cx - 5, top + 5, cx - 5, top + 13, c, 1.1)
    line(cx + 5, top + 5, cx + 5, top + 13, c, 1.1)
    line(cx - 5, top + 13, cx + 5, top + 13, c, 1.1)

    circle_fill(cx, top + 9, 1.15, c)
end

-- Custom large brand image replacing the visible "Fallen-lua" title.
_G.FALLEN_BRAND_IMAGE_PAGE_URL =
    "https://fotovssylku.ru/i/6e2b034a-8d40-4fc0-b6bf-90909e3024ea-%281%29.Q8CyS"

_G.FALLEN_BRAND_IMAGE_SOURCE =
    _G.FALLEN_BRAND_IMAGE_SOURCE
    or nil

_G.FALLEN_BRAND_IMAGE_URL =
    _G.FALLEN_BRAND_IMAGE_URL
    or nil

_G.FALLEN_BRAND_IMAGE_HANDLE =
    _G.FALLEN_BRAND_IMAGE_HANDLE
    or nil

function FALLEN_BRAND_IMAGE_GET()
    local page_url =
        _G.FALLEN_BRAND_IMAGE_PAGE_URL

    if _G.FALLEN_BRAND_IMAGE_SOURCE ~= page_url then
        _G.FALLEN_BRAND_IMAGE_SOURCE = page_url
        _G.FALLEN_BRAND_IMAGE_URL = nil
        _G.FALLEN_BRAND_IMAGE_HANDLE = nil
    end

    if not _G.FALLEN_BRAND_IMAGE_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_BRAND_IMAGE_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_BRAND_IMAGE_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_BRAND_IMAGE_HANDLE =
                LoadImage(
                    _G.FALLEN_BRAND_IMAGE_URL
                )
        end)
    end

    if _G.FALLEN_BRAND_IMAGE_FAILED == _G.FALLEN_BRAND_IMAGE_URL then
        return nil
    end

    local handle =
        _G.FALLEN_BRAND_IMAGE_HANDLE

    if not handle then
        return nil
    end

    if _G.FALLEN_BRAND_IMAGE_READY == handle then
        return handle
    end

    if type(IsImageFailed) == "function" then
        local ok_f, failed = pcall(IsImageFailed, handle)
        if ok_f and failed == true then
            _G.FALLEN_BRAND_IMAGE_FAILED = _G.FALLEN_BRAND_IMAGE_URL
            return nil
        end
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    _G.FALLEN_BRAND_IMAGE_READY = handle
    return handle
end

-- FN icon shown to the left of the FALLEN brand.
_G.FALLEN_BRAND_FN_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%9B%D0%BE%D0%B3%D0%BE%D1%82%D0%B8%D0%BF-FN-%D1%81-%D0%BD%D0%B5%D0%BE%D0%BD%D0%BE%D0%B2%D1%8B%D0%BC-%D1%81%D0%B2%D0%B5%D1%87%D0%B5%D0%BD%D0%B8%D0%B5%D0%BC.1wTRb"
-- Verified raw PNG; unlike the sharing page it is consumable by Drawing.LoadImage.
_G.FALLEN_BRAND_FN_ICON_DIRECT_URL =
    "https://fs.oblakoteka.ru/d.fotovssylku.ru/2026/10/18/LOGOTIP-FN-S-NEONOVYM-SVECENIEM2c678327f787eeec.md.png"


_G.FALLEN_BRAND_FN_ICON_SOURCE =
    _G.FALLEN_BRAND_FN_ICON_SOURCE
    or nil

_G.FALLEN_BRAND_FN_ICON_URL =
    _G.FALLEN_BRAND_FN_ICON_URL
    or nil

_G.FALLEN_BRAND_FN_ICON_HANDLE =
    _G.FALLEN_BRAND_FN_ICON_HANDLE
    or nil

function FALLEN_BRAND_FN_ICON_GET()
    local page_url =
        _G.FALLEN_BRAND_FN_ICON_PAGE_URL

    if _G.FALLEN_BRAND_FN_ICON_SOURCE ~= page_url then
        _G.FALLEN_BRAND_FN_ICON_SOURCE = page_url
        _G.FALLEN_BRAND_FN_ICON_URL = nil
        _G.FALLEN_BRAND_FN_ICON_HANDLE = nil
    end

    if not _G.FALLEN_BRAND_FN_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_BRAND_FN_ICON_URL =
            _G.FALLEN_BRAND_FN_ICON_DIRECT_URL
            or FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_BRAND_FN_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_BRAND_FN_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_BRAND_FN_ICON_URL
                )
        end)
    end

    if _G.FALLEN_BRAND_FN_ICON_FAILED == _G.FALLEN_BRAND_FN_ICON_URL then
        return nil
    end

    local handle =
        _G.FALLEN_BRAND_FN_ICON_HANDLE

    if not handle then
        return nil
    end

    if _G.FALLEN_BRAND_FN_ICON_READY == handle then
        return handle
    end

    if type(IsImageFailed) == "function" then
        local ok_f, failed = pcall(IsImageFailed, handle)
        if ok_f and failed == true then
            _G.FALLEN_BRAND_FN_ICON_FAILED = _G.FALLEN_BRAND_FN_ICON_URL
            return nil
        end
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    _G.FALLEN_BRAND_FN_ICON_READY = handle
    return handle
end


-- Custom World nested-tab image icon.
_G.FALLEN_WORLD_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%91%D0%B5%D0%BB%D1%8B%D0%B9-%D0%B3%D0%BB%D0%BE%D0%B1%D1%83%D1%81-%D0%BD%D0%B0-%D0%BF%D1%80%D0%BE%D0%B7%D1%80%D0%B0%D1%87%D0%BD%D0%BE%D0%BC-%D1%84%D0%BE%D0%BD%D0%B5-%283%29.1hM6a"

_G.FALLEN_WORLD_TAB_ICON_SOURCE =
    _G.FALLEN_WORLD_TAB_ICON_SOURCE
    or nil

_G.FALLEN_WORLD_TAB_ICON_URL =
    _G.FALLEN_WORLD_TAB_ICON_URL
    or nil

_G.FALLEN_WORLD_TAB_ICON_HANDLE =
    _G.FALLEN_WORLD_TAB_ICON_HANDLE
    or nil

function FALLEN_WORLD_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_WORLD_TAB_ICON_PAGE_URL

    if _G.FALLEN_WORLD_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_WORLD_TAB_ICON_SOURCE = page_url
        _G.FALLEN_WORLD_TAB_ICON_URL = nil
        _G.FALLEN_WORLD_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_WORLD_TAB_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_WORLD_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_WORLD_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_WORLD_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_WORLD_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_WORLD_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Custom Armor nested-tab image icon.
_G.FALLEN_ARMOR_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%98%D0%B7%D0%BE%D0%B1%D1%80%D0%B0%D0%B6%D0%B5%D0%BD%D0%B8%D0%B5-ChatGPT-30-%D1%81%D0%B5%D0%BD%D1%82.-2026-%D0%B3.%2C-19-44-16-%281%29.Q8McN"

_G.FALLEN_ARMOR_TAB_ICON_SOURCE =
    _G.FALLEN_ARMOR_TAB_ICON_SOURCE
    or nil

_G.FALLEN_ARMOR_TAB_ICON_URL =
    _G.FALLEN_ARMOR_TAB_ICON_URL
    or nil

_G.FALLEN_ARMOR_TAB_ICON_HANDLE =
    _G.FALLEN_ARMOR_TAB_ICON_HANDLE
    or nil

function FALLEN_ARMOR_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_ARMOR_TAB_ICON_PAGE_URL

    if _G.FALLEN_ARMOR_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_ARMOR_TAB_ICON_SOURCE = page_url
        _G.FALLEN_ARMOR_TAB_ICON_URL = nil
        _G.FALLEN_ARMOR_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_ARMOR_TAB_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_ARMOR_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_ARMOR_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_ARMOR_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_ARMOR_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_ARMOR_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Misc sidebar image icon.
_G.FALLEN_MISC_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%98%D0%B7%D0%BE%D0%B1%D1%80%D0%B0%D0%B6%D0%B5%D0%BD%D0%B8%D0%B5-ChatGPT-27-%D1%81%D0%B5%D0%BD%D1%82.-2026-%D0%B3.%2C-13-40-07-%281%29.fRH4W"

_G.FALLEN_MISC_TAB_ICON_SOURCE =
    _G.FALLEN_MISC_TAB_ICON_SOURCE
    or nil

_G.FALLEN_MISC_TAB_ICON_URL =
    _G.FALLEN_MISC_TAB_ICON_URL
    or nil

_G.FALLEN_MISC_TAB_ICON_HANDLE =
    _G.FALLEN_MISC_TAB_ICON_HANDLE
    or nil

function FALLEN_MISC_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_MISC_TAB_ICON_PAGE_URL

    if _G.FALLEN_MISC_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_MISC_TAB_ICON_SOURCE = page_url
        _G.FALLEN_MISC_TAB_ICON_URL = nil
        _G.FALLEN_MISC_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_MISC_TAB_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_MISC_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_MISC_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_MISC_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_MISC_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_MISC_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Silent sidebar image icon.
_G.FALLEN_SILENT_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%98%D0%B7%D0%BE%D0%B1%D1%80%D0%B0%D0%B6%D0%B5%D0%BD%D0%B8%D0%B5-ChatGPT-27-%D1%81%D0%B5%D0%BD%D1%82.-2026-%D0%B3.%2C-13-37-10-%282%29.fRmkA"

_G.FALLEN_SILENT_TAB_ICON_SOURCE =
    _G.FALLEN_SILENT_TAB_ICON_SOURCE
    or nil

_G.FALLEN_SILENT_TAB_ICON_URL =
    _G.FALLEN_SILENT_TAB_ICON_URL
    or nil

_G.FALLEN_SILENT_TAB_ICON_HANDLE =
    _G.FALLEN_SILENT_TAB_ICON_HANDLE
    or nil

function FALLEN_SILENT_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_SILENT_TAB_ICON_PAGE_URL

    if _G.FALLEN_SILENT_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_SILENT_TAB_ICON_SOURCE = page_url
        _G.FALLEN_SILENT_TAB_ICON_URL = nil
        _G.FALLEN_SILENT_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_SILENT_TAB_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_SILENT_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_SILENT_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_SILENT_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_SILENT_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_SILENT_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Hotkeys panel header image icon.
_G.FALLEN_HOTKEYS_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%91%D0%B5%D0%BB%D1%8B%D0%B5-%D1%81%D0%BB%D0%B0%D0%B9%D0%B4%D0%B5%D1%80%D1%8B-%D0%BD%D0%B0-%D1%87%D1%91%D1%80%D0%BD%D0%BE%D0%BC-%D1%84%D0%BE%D0%BD%D0%B5-%281%29.QFS0k"

_G.FALLEN_HOTKEYS_ICON_SOURCE =
    _G.FALLEN_HOTKEYS_ICON_SOURCE
    or nil

_G.FALLEN_HOTKEYS_ICON_URL =
    _G.FALLEN_HOTKEYS_ICON_URL
    or nil

_G.FALLEN_HOTKEYS_ICON_HANDLE =
    _G.FALLEN_HOTKEYS_ICON_HANDLE
    or nil

function FALLEN_HOTKEYS_ICON_GET()
    local page_url =
        _G.FALLEN_HOTKEYS_ICON_PAGE_URL

    if _G.FALLEN_HOTKEYS_ICON_SOURCE ~= page_url then
        _G.FALLEN_HOTKEYS_ICON_SOURCE = page_url
        _G.FALLEN_HOTKEYS_ICON_URL = nil
        _G.FALLEN_HOTKEYS_ICON_HANDLE = nil
    end

    if not _G.FALLEN_HOTKEYS_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_HOTKEYS_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_HOTKEYS_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_HOTKEYS_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_HOTKEYS_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_HOTKEYS_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Aimbot sidebar image icon.
-- White source image: default is white; selected/hovered state can tint toward accent.
_G.FALLEN_AIMBOT_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%98%D0%B7%D0%BE%D0%B1%D1%80%D0%B0%D0%B6%D0%B5%D0%BD%D0%B8%D0%B5-ChatGPT-27-%D1%81%D0%B5%D0%BD%D1%82.-2026-%D0%B3.%2C-13-30-21-%281%29.fRYJT"

_G.FALLEN_AIMBOT_TAB_ICON_SOURCE =
    _G.FALLEN_AIMBOT_TAB_ICON_SOURCE
    or nil

_G.FALLEN_AIMBOT_TAB_ICON_URL =
    _G.FALLEN_AIMBOT_TAB_ICON_URL
    or nil

_G.FALLEN_AIMBOT_TAB_ICON_HANDLE =
    _G.FALLEN_AIMBOT_TAB_ICON_HANDLE
    or nil

function FALLEN_AIMBOT_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_AIMBOT_TAB_ICON_PAGE_URL

    if _G.FALLEN_AIMBOT_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_AIMBOT_TAB_ICON_SOURCE = page_url
        _G.FALLEN_AIMBOT_TAB_ICON_URL = nil
        _G.FALLEN_AIMBOT_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_AIMBOT_TAB_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_AIMBOT_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_AIMBOT_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_AIMBOT_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_AIMBOT_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_AIMBOT_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Galaxy tracer image.
-- IMPORTANT: this intentionally uses the EXACT same page -> direct URL ->
-- LoadImage -> IsImageReady flow as the Aimbot sidebar icon above.
_G.FALLEN_GALAXY_IMAGE_PAGE_URL =
    "https://fotovssylku.ru/i/roblox-12781800668-420.rg5Xg"

_G.FALLEN_GALAXY_IMAGE_SOURCE =
    _G.FALLEN_GALAXY_IMAGE_SOURCE
    or nil

_G.FALLEN_GALAXY_IMAGE_URL =
    _G.FALLEN_GALAXY_IMAGE_URL
    or nil

_G.FALLEN_GALAXY_IMAGE_HANDLE =
    _G.FALLEN_GALAXY_IMAGE_HANDLE
    or nil

function FALLEN_GALAXY_IMAGE_GET()
    local page_url =
        _G.FALLEN_GALAXY_IMAGE_PAGE_URL

    if _G.FALLEN_GALAXY_IMAGE_SOURCE ~= page_url then
        _G.FALLEN_GALAXY_IMAGE_SOURCE = page_url
        _G.FALLEN_GALAXY_IMAGE_URL = nil
        _G.FALLEN_GALAXY_IMAGE_HANDLE = nil
    end

    if not _G.FALLEN_GALAXY_IMAGE_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_GALAXY_IMAGE_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_GALAXY_IMAGE_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_GALAXY_IMAGE_HANDLE =
                LoadImage(
                    _G.FALLEN_GALAXY_IMAGE_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_GALAXY_IMAGE_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end


-- Visuals sidebar image icon.
-- White source image: tint now works correctly because white pixels can be
-- multiplied to gray while inactive and accent-blue while selected.
-- The fotovssylku page is resolved exactly like the loader image.
_G.FALLEN_VISUALS_TAB_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/2c1e9ed0-c136-4589-a956-816156f82b39-%281%29.fRFN8"

_G.FALLEN_VISUALS_TAB_ICON_SOURCE =
    _G.FALLEN_VISUALS_TAB_ICON_SOURCE
    or nil

_G.FALLEN_VISUALS_TAB_ICON_URL =
    _G.FALLEN_VISUALS_TAB_ICON_URL
    or nil

_G.FALLEN_VISUALS_TAB_ICON_HANDLE =
    _G.FALLEN_VISUALS_TAB_ICON_HANDLE
    or nil

function FALLEN_VISUALS_TAB_ICON_GET()
    local page_url =
        _G.FALLEN_VISUALS_TAB_ICON_PAGE_URL

    if _G.FALLEN_VISUALS_TAB_ICON_SOURCE ~= page_url then
        _G.FALLEN_VISUALS_TAB_ICON_SOURCE = page_url
        _G.FALLEN_VISUALS_TAB_ICON_URL = nil
        _G.FALLEN_VISUALS_TAB_ICON_HANDLE = nil
    end

    if not _G.FALLEN_VISUALS_TAB_ICON_URL then
        -- Resolver is defined later in the script together with the loader.
        -- No legacy vector fallback is used for Visuals.
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        _G.FALLEN_VISUALS_TAB_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
            or page_url
    end

    if not _G.FALLEN_VISUALS_TAB_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        pcall(function()
            _G.FALLEN_VISUALS_TAB_ICON_HANDLE =
                LoadImage(
                    _G.FALLEN_VISUALS_TAB_ICON_URL
                )
        end)
    end

    local handle =
        _G.FALLEN_VISUALS_TAB_ICON_HANDLE

    if not handle then
        return nil
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if not ok
            or ready ~= true
        then
            return nil
        end
    end

    return handle
end

local ICONS = {
    [4] = FALLEN_ICON_SECRET,
}

-- =========================================================
-- New Save button image, handled exactly like other external icon assets.
-- It is queued in the loader's special preloader phase before the menu opens.
_G.FALLEN_SAVE_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/roblox-136566823798983-420-%281%29.1hJPb"
_G.FALLEN_SAVE_ICON_SOURCE = _G.FALLEN_SAVE_ICON_SOURCE or nil
_G.FALLEN_SAVE_ICON_URL = _G.FALLEN_SAVE_ICON_URL or nil
_G.FALLEN_SAVE_ICON_HANDLE = _G.FALLEN_SAVE_ICON_HANDLE or nil

-- Small images in Presets use the existing page-to-raw-image resolver.
-- Do not pass HTML sharing pages to LoadImage. Retry if a request fails;
-- the first attempt happens during the loader's special image preload stage.
local function FALLEN_PRESET_REMOTE_ICON_GET(prefix, page_url)
    local source_key = prefix .. "_SOURCE"
    local url_key = prefix .. "_URL"
    local handle_key = prefix .. "_HANDLE"
    local next_key = prefix .. "_NEXT_RETRY"
    local began_key = prefix .. "_STARTED"
    local now = tick()

    if _G[source_key] ~= page_url then
        _G[source_key] = page_url
        _G[url_key] = nil
        _G[handle_key] = nil
        _G[next_key] = 0
        _G[began_key] = 0
    end

    local handle = _G[handle_key]
    if handle then
        if type(IsImageFailed) == "function" then
            local ok, failed = pcall(IsImageFailed, handle)
            if ok and failed == true then
                _G[handle_key] = nil
                _G[next_key] = now + 5
                handle = nil
            end
        end
        if handle and type(IsImageReady) == "function" then
            local ok, ready = pcall(IsImageReady, handle)
            if ok and ready == true then
                return handle
            end
            -- A stalled request should be eligible for another attempt.
            if now - (_G[began_key] or now) > 8 then
                _G[handle_key] = nil
                _G[next_key] = now + 5
            end
            return nil
        elseif handle then
            return handle
        end
    end

    if now < (_G[next_key] or 0) then return nil end
    _G[next_key] = now + 5
    if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function"
        or type(LoadImage) ~= "function" then
        return nil
    end
    local url = _G[url_key]
    if not url then
        local found = FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url)
        -- An unchanged URL is a sharing page, not an image file.
        if type(found) ~= "string" or found == page_url then
            return nil
        end
        url = found
        _G[url_key] = url
    end
    local ok, new_handle = pcall(LoadImage, url)
    if ok and new_handle then
        _G[handle_key] = new_handle
        _G[began_key] = now
    end
    return nil
end

function FALLEN_SAVE_ICON_GET()
    return FALLEN_PRESET_REMOTE_ICON_GET(
        "FALLEN_SAVE_ICON", _G.FALLEN_SAVE_ICON_PAGE_URL)
end

-- Original contour-cloud picture for the Presets header, not a vector glyph.
_G.FALLEN_PRESETS_CLOUD_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%9C%D0%B8%D0%BD%D0%B8%D0%BC%D0%B0%D0%BB%D0%B8%D1%81%D1%82%D0%B8%D1%87%D0%BD%D1%8B%D0%B9-%D0%BA%D0%BE%D0%BD%D1%82%D1%83%D1%80-%D0%BE%D0%B1%D0%BB%D0%B0%D0%BA%D0%B0-%D0%BD%D0%B0-%D1%87%D1%91%D1%80%D0%BD%D0%BE%D0%BC-%D1%84%D0%BE%D0%BD%D0%B5-%281%29.1s6sY"

function FALLEN_PRESETS_CLOUD_ICON_GET()
    return FALLEN_PRESET_REMOTE_ICON_GET(
        "FALLEN_PRESETS_CLOUD_ICON", _G.FALLEN_PRESETS_CLOUD_ICON_PAGE_URL)
end

-- Search magnifier: resolved and loaded by the same loader as all other UI art.
_G.FALLEN_SEARCH_ICON_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%91%D0%B5%D0%BB%D0%B0%D1%8F-%D0%BB%D1%83%D0%BF%D0%B0-%D0%BD%D0%B0-%D1%87%D1%91%D1%80%D0%BD%D0%BE%D0%BC-%D1%84%D0%BE%D0%BD%D0%B5-%281%29.1wvlF"
_G.FALLEN_SEARCH_ICON_SOURCE = _G.FALLEN_SEARCH_ICON_SOURCE or nil
_G.FALLEN_SEARCH_ICON_URL = _G.FALLEN_SEARCH_ICON_URL or nil
_G.FALLEN_SEARCH_ICON_HANDLE = _G.FALLEN_SEARCH_ICON_HANDLE or nil

function FALLEN_SEARCH_ICON_GET()
    local source = _G.FALLEN_SEARCH_ICON_PAGE_URL
    if _G.FALLEN_SEARCH_ICON_SOURCE ~= source then
        _G.FALLEN_SEARCH_ICON_SOURCE = source
        _G.FALLEN_SEARCH_ICON_URL = nil
        _G.FALLEN_SEARCH_ICON_HANDLE = nil
    end
    if not _G.FALLEN_SEARCH_ICON_URL then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end
        _G.FALLEN_SEARCH_ICON_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(source) or source
    end
    if not _G.FALLEN_SEARCH_ICON_HANDLE and type(LoadImage) == "function" then
        pcall(function()
            _G.FALLEN_SEARCH_ICON_HANDLE = LoadImage(_G.FALLEN_SEARCH_ICON_URL)
        end)
    end
    local img = _G.FALLEN_SEARCH_ICON_HANDLE
    if not img then return nil end
    if type(IsImageFailed) == "function" then
        local ok, failed = pcall(IsImageFailed, img)
        if ok and failed then return nil end
    end
    if type(IsImageReady) == "function" then
        local ok, ready = pcall(IsImageReady, img)
        if not ok or not ready then return nil end
    end
    return img
end

-- Sidebar
-- =========================================================

function FALLEN_SECRET_BRAND_CLICK()
    if A.secret_unlocked then
        return
    end

    local now = tick()
    local elapsed = now - (A.secret_brand_last_click or 0)

    if elapsed <= 1.05 then
        A.secret_brand_clicks = (A.secret_brand_clicks or 0) + 1
    else
        A.secret_brand_clicks = 1
    end

    A.secret_brand_last_click = now

    if (A.secret_brand_clicks or 0) >= 3 then
        A.secret_unlocked = true
        A.secret_brand_clicks = 0
    end
end

local TABS = {
    { group = "COMBAT", label = "Recoil Control" },
    { group = "VISUALS", label = "Visuals" },
    { group = "COMMON", label = "Misc" },
    { group = "SECRET", label = "Secret" },
    { group = "COMBAT", label = "Silent" },
}

local function sidebar_tab(mx, my, clicked, x, y, index)
    local w, h = 150, 30
    local active = S.tab == index
    local hot = hover(mx, my, x, y, w, h)

    A.sidebar_tab_anim[index] =
        A.sidebar_tab_anim[index]
        or (active and 1 or 0)

    -- Exact source tab interpolation factor.
    A.sidebar_tab_anim[index] =
        lerp(
            A.sidebar_tab_anim[index],
            active and 1 or 0,
            0.05
        )

    local a =
        clamp(
            A.sidebar_tab_anim[index],
            0,
            1
        )

    if a > 0.002 then
        rounded_fill(
            x,
            y,
            w,
            h,
            5,
            alpha(C.frame_active, 0.50 * a)
        )
    end

    local ic = C.accent
    local icon = ICONS[index]

    if (index == 1 or index == 2 or index == 3 or index == 5)
        and type(DrawImage) == "function"
    then
        local image_handle = nil

        if index == 1 then
            image_handle = FALLEN_AIMBOT_TAB_ICON_GET()
        elseif index == 2 then
            image_handle = FALLEN_VISUALS_TAB_ICON_GET()
        elseif index == 3 then
            image_handle = FALLEN_MISC_TAB_ICON_GET()
        elseif index == 5 then
            image_handle = FALLEN_SILENT_TAB_ICON_GET()
        end

        if image_handle then
            local transform_scale =
                MENU_UI_TRANSFORM_ACTIVE
                and (MENU_UI_SCALE or 1)
                or 1

            local icon_px =
                math.floor(
                    17
                    * transform_scale
                    + 0.5
                )

            local icon_cx = FALLEN_UI_X(x + 18)
            local icon_cy = FALLEN_UI_Y(y + 15)

            pcall(
                DrawImage,
                image_handle,
                icon_cx - icon_px * 0.5,
                icon_cy - icon_px * 0.5,
                icon_px,
                icon_px,
                ic[1],
                ic[2],
                ic[3],
                MENU_RENDER_ALPHA,
                0
            )
        end
    elseif icon then
        icon(
            x + 10,
            y + 7,
            ic
        )
    end

    text(
        x + 35,
        y + 8,
        TABS[index].label,
        C.text
    )

    if clicked
        and hot
        and S.tab ~= index
    then
        S.tab = index
        S.anim = 0

        A.aim_settings_open = false
        A.aim_part_dropdown_open = false
        A.silent_part_dropdown_open = false
        A.fov_settings_open = false
        A.silent_fov_settings_open = false
        A.damage_numbers_settings_open = false
        A.fov_picker_open = false
        A.world_settings_open = false
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)

        if aim_bind_cancel then
            aim_bind_cancel()
            FALLEN_SILENT_BIND_CANCEL()
        end

        if numeric_stop then
            numeric_stop(true)
        end
    end
end

-- =========================================================
-- Widgets
-- =========================================================

local function section_title(x, y, title)
    -- Source group title: normal case, white at 50% alpha.
    text(x + 12, y, tostring(title), C.text_faint)
end

local function card(x, y, w, h, r)
    -- Calls use title+25; source group_box begins at title+20.
    rounded_outline(x, y - 5, w, h + 5, 6, C.border, 1, C.group_box_bg)
end

local function row_hover(mx, my, x, y, w, h)
    -- Source widgets don't paint a full-row hover slab.
    return hover(mx, my, x, y, w, h)
end

function FALLEN_HOVER_TEXT(key, hot, base_color)
    if hot then
        return C.text
    end

    return base_color or C.text_dim
end

FALLEN_DROPDOWN_MODAL_SPECS = {
    { "aim_part_dropdown_open", "aim_part_dropdown_anim" },
    { "silent_part_dropdown_open", "silent_part_dropdown_anim" },
    { "bullet_tracer_style_open", "bullet_tracer_style_anim" },
    { "bullet_tracer_animation_open", "bullet_tracer_animation_anim" },
    { "hit_effect_style_open", "hit_effect_style_anim" },
    { "armor_mode_dropdown_open", "armor_mode_dropdown_anim" },
    { "menu_scale_dropdown_open", "menu_scale_dropdown_anim" },
    { "menu_type_dropdown_open", "menu_type_dropdown_anim" },
    { "secret_crosshair_style_open", "secret_crosshair_style_anim" },
    { "config_open", nil },
}

function FALLEN_ANY_DROPDOWN_MODAL_ACTIVE(except_flag)
    for _, spec in ipairs(FALLEN_DROPDOWN_MODAL_SPECS) do
        local flag = spec[1]
        local anim_key = spec[2]

        if flag ~= except_flag then
            if A[flag] == true then
                return true
            end

            if anim_key
                and (tonumber(A[anim_key]) or 0) > 0.02
            then
                return true
            end
        end
    end

    return false
end

function FALLEN_DROPDOWN_TRIGGER_ALLOWED(clicked, self_flag)
    if not clicked then
        return false
    end

    return
        not FALLEN_ANY_DROPDOWN_MODAL_ACTIVE(
            self_flag
        )
end

-- Neverlose-style 1px outline around every pill switch.
-- The border and fill are opaque to avoid layered-alpha seams.
-- v117 track geometry: real circles/filled body instead of individual
-- 1px strips. Keep the same geometry throughout the menu fade.
local function draw_switch_track(x, y, w, h, off_color, on_color, t)
    local progress = clamp(tonumber(t) or 0, 0, 1)
    local rounding = math.floor(h * 0.5)
    local border = { 0.16, 0.16, 0.17, 1.0 }
    local inside = mix_color(off_color, on_color, progress)
    -- Do not suppress the outline while the menu animates in.
    -- Using the v117 smooth opaque-path geometry for both layers also
    -- avoids the jagged outline from the v119 pixel-strip version.
    rounded_fill_opaque(x, y, w, h, rounding, border)
    rounded_fill_opaque(
        x + 1, y + 1, w - 2, h - 2,
        math.max(0, rounding - 1), inside
    )
end

-- Reusable dependency animation for every three-dot settings panel.
-- State and animation never go into configs; only existing settings do.
local FALLEN_NESTED_STATE = {}
local function fallen_nested_amount(key, enabled)
    local now = tick()
    local target = enabled and 1 or 0
    local state = FALLEN_NESTED_STATE[key]
    if not state then
        state = { value = target, last = now }
        FALLEN_NESTED_STATE[key] = state
    end
    local dt = clamp(now - state.last, 0, 0.05)
    state.last = now
    state.value = exp_chase(state.value, target, 10, dt)
    if math.abs(state.value - target) < 0.001 then
        state.value = target
    end
    return clamp(state.value, 0, 1)
end

local function fallen_nested_alpha(v)
    return ease_out_cubic(clamp((v - 0.10) / 0.90, 0, 1))
end


local FALLEN_POPUP_CHECK_KEYS = {
    aim_fov_glow_enabled = true,
    aim_fov_filled = true,
    silent_fov_glow_enabled = true,
    silent_fov_filled = true,
    world_show_names = true,
    world_show_distance = true,
    world_show_icons = true,
    world_fade_distance = true,
    world_icon_glow_enabled = true,
    armor_glow_enabled = true,
    menu_glow_enabled = true,
    menu_snow = true,
    menu_rain = true,
    menu_lightning = true,
    menu_dark_background = true,
    keybinds_list_enabled = true,
    secret_enabled = true,
}

-- One checkmark animation for ALL settings panels (including Bases and Plants).
-- Unlike frame-step lerps, elapsed-time interpolation has a consistent speed at
-- any framerate and on the very first frame after a popup opens.
local FALLEN_CHECK_ANIM = {}
local FALLEN_CHECK_SPEED = 10

local function fallen_check_progress(key, enabled)
    local now = tick()
    local target = enabled and 1 or 0
    local state = FALLEN_CHECK_ANIM[key]
    if not state then
        state = {value = target, last = now}
        FALLEN_CHECK_ANIM[key] = state
    end
    local dt = clamp(now - state.last, 0, 0.05)
    state.last = now
    state.value = exp_chase(state.value, target, FALLEN_CHECK_SPEED, dt)
    if math.abs(state.value - target) < 0.002 then
        state.value = target
    end
    return clamp(state.value, 0, 1)
end

local function fallen_draw_settings_check(x, y, label, key, hot)
    local progress = fallen_check_progress(key, S[key] == true)
    -- One identical easing curve for the entering and leaving checkmark.
    -- Linear alpha along the exp tween avoids the fast ease_out_cubic jump.
    local eased = progress * progress * (3 - 2 * progress)
    local opacity = progress
    local check_x, check_y = x + 17, y + 20.5
    if opacity > 0.001 then
        local ink = alpha(C.text, opacity)
        line(check_x - 5, check_y, check_x - 1, check_y + 4, ink, 1.4)
        line(check_x - 1, check_y + 4, check_x + 6, check_y - 4, ink, 1.4)
    end
    text(x + 13 + 18 * eased, y + 14, label,
        hot and C.text or mix_color(C.text_dim, C.text, eased))
    return progress
end

local function FALLEN_DRAW_BIND_CONTEXT(mx, my, clicked)
    local target = A.bind_context or A.bind_last_context
    if not target then return end
    local now = tick()
    local dt = clamp(now - (A.bind_popup_last_t or now), 0, 0.06)
    A.bind_popup_last_t = now
    local fast = 1 - math.exp(-dt * 15)
    local opening = A.bind_context ~= nil
    A.bind_popup_anim = A.bind_popup_anim + ((opening and 1 or 0) - A.bind_popup_anim) * fast
    if not opening and A.bind_popup_anim < 0.012 then
        A.bind_popup_anim = 0
        A.bind_submenu_anim = 0
        A.bind_last_context = nil
        return
    end

    local x, y = A.bind_popup_x, A.bind_popup_y
    local w, h, subw = 168, 151, 209
    local sx = x + w + 6
    local suby = y - 2
    local key_name = target == "aim" and "aim_hold_key" or "silent_key"
    local mode_name = target == "aim" and "aim_bind_mode" or "silent_bind_mode"
    local visible_name = target == "aim" and "aim_bind_visible" or "silent_bind_visible"
    local listening = target == "aim" and A.aim_bind_listening or A.silent_bind_listening
    local vk = tonumber(S[key_name]) or 0
    local key_text = listening and "Press key..." or aim_vk_name(vk)
    local main_hot = hover(mx, my, x, y, w, h)
    local sub_target = opening and A.bind_submenu_open and 1 or 0
    A.bind_submenu_anim = A.bind_submenu_anim + (sub_target - A.bind_submenu_anim) * fast
    local submenu_visible = A.bind_submenu_anim > 0.025
    local sub_hot = submenu_visible and hover(mx, my, sx, suby, subw, 186)
    local old_alpha = MENU_RENDER_ALPHA
    local main_alpha = clamp(A.bind_popup_anim, 0, 1)

    MENU_RENDER_ALPHA = old_alpha * main_alpha
    rounded_fill(x, y, w, h, 9, {0.050, 0.054, 0.067, 0.99})
    rounded_outline(x, y, w, h, 9, {0.18, 0.19, 0.23, 0.93}, 1,
        {0.050, 0.054, 0.067, 0.99})

    local function main_row(row, label, hint)
        local ry = y + 7 + row * 35
        local hot = hover(mx, my, x+7, ry, w-14, 33)
        if hot then
            rounded_fill(x+7, ry, w-14, 33, 5, {0.120, 0.125, 0.150, 1})
        end
        text(x+16, ry+10, label, row == 3 and {0.90, 0.40, 0.44, 1} or C.text)
        if hint then text(x+w-20, ry+10, ">", C.text_dim) end
        return hot
    end
    local open_hot = main_row(0, vk > 0 and key_text or "Unbound", true)
    local all_hot = main_row(1, "All Hotkeys", false)
    local new_hot = main_row(2, "New Hotkey", false)
    local reset_hot = main_row(3, "Reset", false)

    if submenu_visible then
        MENU_RENDER_ALPHA = old_alpha * main_alpha * clamp(A.bind_submenu_anim, 0, 1)
        rounded_fill(sx, suby, subw, 186, 9, {0.050, 0.054, 0.067, 0.99})
        rounded_outline(sx, suby, subw, 186, 9, {0.18, 0.19, 0.23, 0.93}, 1,
            {0.050, 0.054, 0.067, 0.99})
        local keyhot = hover(mx, my, sx+7, suby+7, subw-14, 35)
        if keyhot then rounded_fill(sx+7, suby+7, subw-14, 35, 5, C.button_hovered) end
        text(sx+14, suby+18, "Key", C.text)
        text(sx+subw-14-math.min(#key_text*6, 87), suby+18, key_text,
            listening and C.accent or C.text_dim)
        line(sx+10, suby+46, sx+subw-10, suby+46, C.divider, 1)
        text(sx+14, suby+59, "Mode", C.text)
        local segment_x, segment_y = sx+85, suby+52
        rounded_fill(segment_x, segment_y, 110, 29, 7, C.frame_inactive)
        local is_toggle = S[mode_name] == "Toggle"
        local hold_hot = hover(mx, my, segment_x+2, segment_y+2, 53, 25)
        local toggle_hot = hover(mx, my, segment_x+55, segment_y+2, 53, 25)
        local mode_target = is_toggle and 1 or 0
        if A.bind_mode_anim == nil then A.bind_mode_anim = mode_target end
        A.bind_mode_anim = A.bind_mode_anim + (mode_target - A.bind_mode_anim) * fast
        rounded_fill(segment_x+2+53*A.bind_mode_anim, segment_y+2, 53, 25, 6,
            {0.17, 0.24, 0.43, 1})
        centered_text(segment_x+28, segment_y+9, "Hold", is_toggle and C.text_dim or C.text)
        centered_text(segment_x+82, segment_y+9, "Toggle", is_toggle and C.text or C.text_dim)
        line(sx+10, suby+89, sx+subw-10, suby+89, C.divider, 1)
        text(sx+14, suby+105, "Active", C.text_dim)
        local active = FALLEN_BIND_ACTIVE(target)
        text(sx+subw-43, suby+105, active and "ON" or "OFF",
            active and C.accent or C.text_dim)
        text(sx+14, suby+136, "Visible", C.text)
        local visible_hot = hover(mx, my, sx+subw-47, suby+126, 34, 25)
        local visible = S[visible_name] ~= false
        draw_switch_track(sx+subw-44, suby+130, 30, 17,
            C.frame_inactive, C.frame_active, visible and 1 or 0)
        circle_fill(sx+subw-36+(visible and 14 or 0), suby+138.5, 7,
            visible and C.accent or C.text_dim)
        line(sx+10, suby+159, sx+subw-10, suby+159, C.divider, 1)
        local delete_hot = hover(mx, my, sx+6, suby+160, subw-12, 25)
        text(sx+14, suby+168, "Delete", {0.95, 0.42, 0.46, 1})

        if clicked and opening and A.bind_submenu_anim > 0.90 then
            if keyhot then
                if target == "aim" then aim_bind_start() else FALLEN_SILENT_BIND_START() end
            elseif hold_hot or toggle_hot then
                S[mode_name] = toggle_hot and "Toggle" or "Hold"
                A[target == "aim" and "bind_latch_aim" or "bind_latch_silent"] = false
                A[target == "aim" and "bind_prev_aim" or "bind_prev_silent"] = false
            elseif visible_hot then
                S[visible_name] = not visible
            elseif delete_hot then
                S[key_name] = 0
                if target == "silent" then FALLEN_SILENT_SET_KEY(0) end
                A[target == "aim" and "bind_latch_aim" or "bind_latch_silent"] = false
                A.bind_submenu_open = false
            end
        end
    end

    MENU_RENDER_ALPHA = old_alpha
    if clicked and opening and main_alpha > 0.85 then
        if open_hot then
            A.bind_submenu_open = not A.bind_submenu_open
        elseif all_hot then
            S.keybinds_list_enabled = true
            A.bind_submenu_open = true
        elseif new_hot then
            A.bind_submenu_open = true
            if target == "aim" then aim_bind_start() else FALLEN_SILENT_BIND_START() end
        elseif reset_hot then
            S[key_name] = target == "aim" and 0x06 or 0
            if target == "silent" then FALLEN_SILENT_SET_KEY(0) end
            S[mode_name] = "Hold"
            A[target == "aim" and "bind_latch_aim" or "bind_latch_silent"] = false
            A.bind_submenu_open = false
        elseif not (main_hot or sub_hot) then
            FALLEN_BIND_CONTEXT_CLOSE()
        end
    end
end


local function toggle_row(mx, my, clicked, x, y, w, label, key, extra)
    clicked =
        clicked
        and not FALLEN_ANY_DROPDOWN_MODAL_ACTIVE()

    local h = 41
    local hot = row_hover(mx, my, x, y, w, h)
    local value = S[key] == true

    -- Prime BEFORE click changes S[key]. If the first observed frame is
    -- the click itself, initializing from the new value skips the ON tween.
    if FALLEN_POPUP_CHECK_KEYS[key] then
        fallen_check_progress(key, value)
    end

    if clicked and hot then
        value = not value
        S[key] = value

        -- A new Menu Glow toggle needs a visible first-use preset.
        if key == "menu_glow_enabled" and value == true then
            if (tonumber(S.menu_glow_strength) or 0) <= 0 then
                S.menu_glow_strength = 70
            end
            if (tonumber(S.menu_glow_v) or 0) <= 0.001 then
                S.menu_glow_v = 1
            end
        end

        if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function" then
            pcall(
                FALLEN_SILENT_UI_VALUE_CHANGED,
                key,
                value
            )
        end
    end

    if FALLEN_POPUP_CHECK_KEYS[key] then
        if hot then
            rounded_fill(x + 5, y + 4, w - 10, h - 8, 5, C.button_hovered)
        end
        fallen_draw_settings_check(x, y, label, key, hot)
        return
    end

    local target = value and 1 or 0
    local anim = A.toggles[key]
    if anim == nil then anim = target end
    anim = lerp(anim, target, 0.08)
    if math.abs(anim - target) < 0.0015 then anim = target end
    A.toggles[key] = anim

    text(
        x + 13,
        y + 14,
        label,
        value and C.text or C.text_dim
    )

    if extra then
        local dots_x = x + w - 76
        local dots_y = y + 8
        local dots_w = 27
        local dots_h = 25
        local dots_hot = hover(mx, my, dots_x, dots_y, dots_w, dots_h)

        if dots_hot then
            rounded_fill(
                dots_x,
                dots_y,
                dots_w,
                dots_h,
                4,
                C.button_hovered
            )
        end

        centered_text(
            dots_x + dots_w * 0.5,
            y + 13,
            "...",
            dots_hot and C.text or C.text_dim
        )
    end

    -- Exact source switch geometry: 30x17, radius 10, knob radius 7.
    local tx = x + w - 42
    local ty = y + 12
    local tw, th = 30, 17

    draw_switch_track(tx, ty, tw, th, C.frame_inactive, C.frame_active, anim)

    local knob_x = tx + 8 + 14 * anim

    circle_fill(
        knob_x,
        ty + th * 0.5,
        7,
        value and C.accent or C.text_dim
    )
end

local function slider_row(mx, my, clicked, lmb, x, y, w, label, key, minv, maxv, fmt)
    local dropdown_modal =
        FALLEN_ANY_DROPDOWN_MODAL_ACTIVE()

    clicked =
        clicked
        and not dropdown_modal

    -- A popup's "clicked" is an edge event: it becomes false after
    -- the first held frame. Keep a slider that was captured by that
    -- first click active for the entire physical mouse hold.
    -- Only an already-captured slider can use this continuation path;
    -- it cannot activate another widget or start a drag behind a popup.
    local continuing_drag =
        A.active_slider == key
        and key_down(VK_LBUTTON)

    lmb =
        (lmb or continuing_drag)
        and not dropdown_modal

    local h = 41
    row_hover(mx, my, x, y, w, h)

    local number_w = 38
    local number_h = 18
    local number_x = x + w - number_w - 10
    local number_y = y + 11

    -- Source slider: 92px bar immediately left of the value box.
    local track_w = 92
    local track_x = number_x - 8 - track_w
    local track_y = y + 19

    local current = tonumber(S[key]) or minv
    current = clamp(current, minv, maxv)

    if A.slider_target[key] == nil then
        A.slider_target[key] = current
    end

    if A.slider_visual[key] == nil then
        A.slider_visual[key] = current
    end

    local value_hot =
        hover(
            mx,
            my,
            number_x,
            number_y,
            number_w,
            number_h
        )

    if clicked and value_hot then
        A.active_slider = nil

        if A.numeric.active_key ~= key then
            numeric_start(key, minv, maxv, fmt)
        end
    end

    local editing = A.numeric.active_key == key

    local track_hot =
        hover(
            mx,
            my,
            track_x - 6,
            y + 7,
            track_w + 12,
            27
        )

    if clicked and track_hot and not value_hot then
        numeric_stop(true)
        A.active_slider = key
    end

    local active = A.active_slider == key

    if active and lmb then
        local nt =
            clamp(
                (mx - FALLEN_UI_X(track_x))
                / FALLEN_UI_LEN(track_w),
                0,
                1
            )

        A.slider_target[key] =
            minv
            + (maxv - minv) * nt
    end

    local target =
        clamp(
            A.slider_target[key] or current,
            minv,
            maxv
        )

    if editing then
        current =
            clamp(
                tonumber(S[key]) or current,
                minv,
                maxv
            )
    else
        current =
            lerp(
                current,
                target,
                active and 0.34 or 0.22
            )

        if math.abs(current - target) < (maxv - minv) * 0.0002 then
            current = target
        end

        S[key] = current

        if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function"
            and (
                key == "silent_max_dist"
                or key == "silent_fov"
            )
        then
            FALLEN_SILENT_UI_VALUE_CHANGED(
                key,
                current
            )
        end
    end

    -- Source SliderScalar visual lerp = 0.125f.
    local visual = A.slider_visual[key]
    visual = lerp(visual, current, 0.125)

    if math.abs(visual - current) < (maxv - minv) * 0.00015 then
        visual = current
    end

    A.slider_visual[key] = visual

    local t =
        clamp(
            (visual - minv) / (maxv - minv),
            0,
            1
        )

    text(
        x + 13,
        y + 14,
        label,
        C.text_dim
    )

    rounded_fill(
        track_x,
        track_y,
        track_w,
        4,
        4,
        C.frame_active
    )

    rounded_fill(
        track_x,
        track_y,
        track_w * t,
        4,
        4,
        C.accent
    )

    circle_fill(
        track_x + track_w * t - 2,
        track_y + 2,
        6,
        C.accent
    )

    rounded_fill(
        number_x,
        number_y,
        number_w,
        number_h,
        4,
        C.frame_inactive
    )

    if editing then
        rounded_fill(
            number_x,
            number_y,
            number_w,
            number_h,
            4,
            alpha(C.frame_active, 0.65)
        )
    end

    rounded_outline(
        number_x,
        number_y,
        number_w,
        number_h,
        4,
        C.border,
        1,
        editing
            and alpha(C.frame_active, 0.65)
            or C.frame_inactive
    )

    local shown

    if editing then
        shown = A.numeric.buffer

        if math.floor(tick() * 2) % 2 == 0 then
            shown = shown .. "|"
        end
    elseif fmt == "int" then
        shown =
            tostring(
                math.floor(
                    (tonumber(S[key]) or minv)
                    + 0.5
                )
            )
    else
        shown =
            string.format(
                "%.2f",
                tonumber(S[key]) or minv
            )
    end

    centered_text(
        number_x + number_w * 0.5,
        number_y + 4,
        shown,
        C.text
    )
end

-- =========================================================
-- Fallen-lua Aimbot page
-- =========================================================

local function hsv_to_rgb(h, s, v)
    h = (tonumber(h) or 0) % 1
    s = clamp(tonumber(s) or 0, 0, 1)
    v = clamp(tonumber(v) or 0, 0, 1)

    if s <= 0 then
        return v, v, v
    end

    local hh = h * 6
    local i = math.floor(hh)
    local f = hh - i

    local p = v * (1 - s)
    local q = v * (1 - s * f)
    local t = v * (1 - s * (1 - f))

    i = i % 6

    if i == 0 then return v, t, p end
    if i == 1 then return q, v, p end
    if i == 2 then return p, v, t end
    if i == 3 then return p, q, v end
    if i == 4 then return t, p, v end
    return v, p, q
end

local function fov_color()
    local r, g, b =
        hsv_to_rgb(
            S.aim_fov_h,
            S.aim_fov_s,
            S.aim_fov_v
        )

    return {
        r,
        g,
        b,
        clamp((tonumber(S.aim_fov_alpha) or 100) / 100, 0, 1),
    }
end

function FALLEN_SILENT_FOV_COLOR()
    local r, g, b =
        hsv_to_rgb(
            S.silent_fov_h,
            S.silent_fov_s,
            S.silent_fov_v
        )

    return {
        r,
        g,
        b,
        clamp(
            (tonumber(S.silent_fov_alpha) or 100) / 100,
            0,
            1
        ),
    }
end


function FALLEN_SILENT_FOV_GLOW_COLOR()
    local r, g, b =
        hsv_to_rgb(
            S.silent_fov_glow_h,
            S.silent_fov_glow_s,
            S.silent_fov_glow_v
        )

    return {
        r,
        g,
        b,
        clamp(
            (tonumber(S.silent_fov_glow_alpha) or 70) / 100,
            0,
            1
        ),
    }
end


function FALLEN_FOV_GLOW_COLOR()
    local r, g, b =
        hsv_to_rgb(
            S.aim_fov_glow_h,
            S.aim_fov_glow_s,
            S.aim_fov_glow_v
        )

    return {
        r,
        g,
        b,
        clamp((tonumber(S.aim_fov_glow_alpha) or 70) / 100, 0, 1),
    }
end

function FALLEN_RGBA_HEX(r, g, b, a)
    local rr = math.floor(clamp(r, 0, 1) * 255 + 0.5)
    local gg = math.floor(clamp(g, 0, 1) * 255 + 0.5)
    local bb = math.floor(clamp(b, 0, 1) * 255 + 0.5)
    local aa = math.floor(clamp(a or 1, 0, 1) * 255 + 0.5)

    return string.format("#%02X%02X%02X%02X", rr, gg, bb, aa)
end


function FALLEN_RGB_TO_HSV(r, g, b)
    r = clamp(tonumber(r) or 0, 0, 1)
    g = clamp(tonumber(g) or 0, 0, 1)
    b = clamp(tonumber(b) or 0, 0, 1)

    local maxv = math.max(r, g, b)
    local minv = math.min(r, g, b)
    local d = maxv - minv

    local h = 0
    local s =
        maxv <= 0
        and 0
        or (d / maxv)

    if d > 0 then
        if maxv == r then
            h = ((g - b) / d) % 6
        elseif maxv == g then
            h = ((b - r) / d) + 2
        else
            h = ((r - g) / d) + 4
        end

        h = h / 6
    end

    return h % 1, s, maxv
end

function FALLEN_COLOR_INPUT_IS(kind, prefix)
    local ci = A.color_input

    return
        ci.focus == true
        and ci.kind == kind
        and ci.prefix == prefix
end

function FALLEN_COLOR_INPUT_EDGE(vk)
    local ci = A.color_input
    local down = key_down(vk)
    local old = ci.prev[vk] == true
    ci.prev[vk] = down
    return down and not old
end

function FALLEN_COLOR_INPUT_APPLY()
    local ci = A.color_input

    if not ci.focus
        or not ci.prefix
        or not ci.kind
    then
        return
    end

    if ci.kind == "hex" then
        local raw =
            string.upper(
                tostring(ci.buffer or "")
            )

        raw =
            string.gsub(
                raw,
                "[^0-9A-F]",
                ""
            )

        -- New format: RRGGBBAA.
        -- The final AA byte controls transparency.
        if #raw ~= 8 then
            return
        end

        local rr =
            tonumber(
                string.sub(raw, 1, 2),
                16
            )

        local gg =
            tonumber(
                string.sub(raw, 3, 4),
                16
            )

        local bb =
            tonumber(
                string.sub(raw, 5, 6),
                16
            )

        local aa =
            tonumber(
                string.sub(raw, 7, 8),
                16
            )

        if rr == nil
            or gg == nil
            or bb == nil
            or aa == nil
        then
            return
        end

        local h, s, v =
            FALLEN_RGB_TO_HSV(
                rr / 255,
                gg / 255,
                bb / 255
            )

        S[ci.prefix .. "_h"] = h
        S[ci.prefix .. "_s"] = s
        S[ci.prefix .. "_v"] = v

        S[ci.prefix .. "_alpha"] =
            math.floor(
                clamp(
                    (aa / 255) * 100,
                    0,
                    100
                )
                + 0.5
            )
    end
end

function FALLEN_COLOR_INPUT_STOP(accept)
    local ci = A.color_input

    if ci.focus
        and accept == false
        and ci.prefix
    then
        S[ci.prefix .. "_h"] =
            ci.original_h

        S[ci.prefix .. "_s"] =
            ci.original_s

        S[ci.prefix .. "_v"] =
            ci.original_v

        S[ci.prefix .. "_alpha"] =
            ci.original_alpha
    elseif ci.focus
        and accept ~= false
    then
        FALLEN_COLOR_INPUT_APPLY()
    end

    ci.focus = false
    ci.kind = nil
    ci.prefix = nil
    ci.buffer = ""
    ci.replace_on_type = false
    ci.prev = {}
end

function FALLEN_COLOR_INPUT_START(kind, prefix)
    local ci = A.color_input

    FALLEN_COLOR_INPUT_STOP(true)

    ci.focus = true
    ci.kind = kind
    ci.prefix = prefix
    ci.replace_on_type = true
    ci.prev = {}

    ci.original_h =
        tonumber(
            S[prefix .. "_h"]
        )
        or 0

    ci.original_s =
        tonumber(
            S[prefix .. "_s"]
        )
        or 0

    ci.original_v =
        tonumber(
            S[prefix .. "_v"]
        )
        or 1

    ci.original_alpha =
        tonumber(
            S[prefix .. "_alpha"]
        )
        or 100

    local r, g, b =
        hsv_to_rgb(
            ci.original_h,
            ci.original_s,
            ci.original_v
        )

    ci.buffer =
        string.sub(
            FALLEN_RGBA_HEX(
                r,
                g,
                b,
                clamp(
                    ci.original_alpha / 100,
                    0,
                    1
                )
            ),
            2
        )

    numeric_stop(true)

    if A.config_input_focus
        and FALLEN_CONFIGS
        and FALLEN_CONFIGS.input_focus
    then
        FALLEN_CONFIGS.input_focus(false)
    end
end

function FALLEN_COLOR_INPUT_POLL()
    local ci = A.color_input

    if not ci.focus then
        return
    end

    if FALLEN_COLOR_INPUT_EDGE(0x0D) then
        FALLEN_COLOR_INPUT_STOP(true)
        return
    end

    if FALLEN_COLOR_INPUT_EDGE(0x1B) then
        FALLEN_COLOR_INPUT_STOP(false)
        return
    end

    -- Ctrl+V paste for the custom HEX8 field.
    -- This is a Drawing-based input, not a native Windows textbox,
    -- so clipboard paste has to be handled explicitly.
    local ctrl_down =
        key_down(0x11)
        or key_down(0xA2)
        or key_down(0xA3)

    if ci.kind == "hex"
        and ctrl_down
        and FALLEN_COLOR_INPUT_EDGE(0x56)
    then
        local clip = ""

        if type(get_clipboard) == "function" then
            local ok, value =
                pcall(
                    get_clipboard
                )

            if ok and value ~= nil then
                clip =
                    tostring(value)
            end
        end

        local raw =
            string.upper(
                clip
            )

        raw =
            string.gsub(
                raw,
                "[^0-9A-F]",
                ""
            )

        -- Accept both ordinary RGB HEX and the new RGBA HEX8 format.
        -- RGB input gets FF alpha automatically.
        if #raw == 6 then
            raw =
                raw
                .. "FF"
        elseif #raw > 8 then
            raw =
                string.sub(
                    raw,
                    1,
                    8
                )
        end

        if #raw == 8 then
            ci.buffer = raw
            ci.replace_on_type = false
            FALLEN_COLOR_INPUT_APPLY()
        end

        return
    end

    if FALLEN_COLOR_INPUT_EDGE(0x08) then
        ci.replace_on_type = false

        ci.buffer =
            string.sub(
                ci.buffer or "",
                1,
                math.max(
                    0,
                    #(ci.buffer or "") - 1
                )
            )

        FALLEN_COLOR_INPUT_APPLY()
        return
    end

    if ci.kind ~= "hex" then
        return
    end

    for digit = 0, 9 do
        if FALLEN_COLOR_INPUT_EDGE(0x30 + digit)
            or FALLEN_COLOR_INPUT_EDGE(0x60 + digit)
        then
            if ci.replace_on_type then
                ci.buffer = ""
                ci.replace_on_type = false
            end

            if #ci.buffer < 8 then
                ci.buffer =
                    ci.buffer
                    .. tostring(digit)
            end

            FALLEN_COLOR_INPUT_APPLY()
            return
        end
    end

    for vk = 0x41, 0x46 do
        if FALLEN_COLOR_INPUT_EDGE(vk) then
            if ci.replace_on_type then
                ci.buffer = ""
                ci.replace_on_type = false
            end

            if #ci.buffer < 8 then
                ci.buffer =
                    ci.buffer
                    .. string.char(vk)
            end

            FALLEN_COLOR_INPUT_APPLY()
            return
        end
    end
end

-- Single rounded-square Color Picker preview for every page and popup.
local function fallen_color_swatch(x, y, w, h, c)
    c = c or C.white
    local sz = math.min(w, h)
    local bx = x + (w - sz) * 0.5
    local by = y + (h - sz) * 0.5
    local border = {0.16, 0.16, 0.17, 1}
    local fill_color = {
        c[1] or 1, c[2] or 1, c[3] or 1,
        math.max(c[4] or 1, 0.01)
    }
    rounded_outline(bx, by, sz, sz, 4, border, 1, fill_color)
end

local function color_preview(x, y, w, h, override_color)
    fallen_color_swatch(x, y, w, h, override_color or fov_color())
end

local function fallen_open_color_at(prefix, x, y, size)
    FALLEN_COLOR_INPUT_STOP(true)
    if A.world_color_picker_open and A.world_color_picker_key == prefix then
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
    else
        A.world_color_picker_key = prefix
        A.world_color_picker_open = true
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
    end
    A.world_color_picker_anchor_x = FALLEN_UI_X(x)
    A.world_color_picker_anchor_y = FALLEN_UI_Y(y)
    A.world_color_picker_anchor_w = FALLEN_UI_LEN(size)
    A.world_color_picker_anchor_h = FALLEN_UI_LEN(size)
    numeric_stop(true)
end

local function checker_strip(x, y, w, h)
    local cell = 7
    local cols = math.ceil(w / cell)
    local rows = math.ceil(h / cell)

    for yy = 0, rows - 1 do
        for xx = 0, cols - 1 do
            local light = ((xx + yy) % 2 == 0)
            local v = light and 0.64 or 0.38

            fill(
                x + xx * cell,
                y + yy * cell,
                math.min(cell, w - xx * cell),
                math.min(cell, h - yy * cell),
                { v, v, v, 1 }
            )
        end
    end
end

local AIM_PARTS = {
    "Head",
    "Torso",
    "UpperTorso",
    "LowerTorso",
    "HumanoidRootPart",
}

local function aim_settings_step_anim()
    local now = tick()

    if A.aim_settings_last_t == nil then
        A.aim_settings_last_t = now
    end

    local dt = clamp(now - A.aim_settings_last_t, 0, 0.05)
    A.aim_settings_last_t = now

    local target =
        A.aim_settings_open
        and 1
        or 0

    -- Quick open, smooth retract.
    local speed = 14

    A.aim_settings_anim =
        exp_chase(
            A.aim_settings_anim or 0,
            target,
            speed,
            dt
        )

    -- Do not keep an asymptotic invisible tail alive for another second.
    if target == 0
        and (A.aim_settings_anim or 0) < 0.018
    then
        A.aim_settings_anim = 0
    elseif target == 1
        and (A.aim_settings_anim or 0) > 0.992
    then
        A.aim_settings_anim = 1
    end

    return clamp(A.aim_settings_anim or 0, 0, 1)
end

function FALLEN_FOV_SETTINGS_STEP_ANIM()
    local now = tick()

    if A.fov_settings_last_t == nil then
        A.fov_settings_last_t = now
    end

    local dt = clamp(now - A.fov_settings_last_t, 0, 0.05)
    A.fov_settings_last_t = now

    local target =
        A.fov_settings_open
        and 1
        or 0

    local speed = 14

    A.fov_settings_anim =
        exp_chase(
            A.fov_settings_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.fov_settings_anim or 0) < 0.018
    then
        A.fov_settings_anim = 0
    elseif target == 1
        and (A.fov_settings_anim or 0) > 0.992
    then
        A.fov_settings_anim = 1
    end

    return clamp(A.fov_settings_anim or 0, 0, 1)
end

local function aim_part_dropdown_step_anim()
    local now = tick()

    if A.aim_part_dropdown_last_t == nil then
        A.aim_part_dropdown_last_t = now
    end

    local dt = clamp(now - A.aim_part_dropdown_last_t, 0, 0.05)
    A.aim_part_dropdown_last_t = now

    local target =
        A.aim_part_dropdown_open
        and 1
        or 0

    local speed =
        target > (A.aim_part_dropdown_anim or 0)
        and 16
        or 12

    A.aim_part_dropdown_anim =
        exp_chase(
            A.aim_part_dropdown_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs((A.aim_part_dropdown_anim or 0) - target) < 0.0015 then
        A.aim_part_dropdown_anim = target
    end

    return clamp(A.aim_part_dropdown_anim or 0, 0, 1)
end

local function draw_aim_part_dropdown(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        aim_part_dropdown_step_anim()

    if anim <= 0.004
        and not A.aim_part_dropdown_open
    then
        return false
    end

    local item_h = 27
    local full_h = #AIM_PARTS * item_h

    -- Real downward expansion: top stays fixed, bottom grows down.
    local eased =
        ease_out_cubic(anim)

    local visible_h =
        full_h * eased

    local panel_y = y
    local panel_h = math.max(2, visible_h)

    FALLEN_POPUP_GLOW(x, panel_y, w, panel_h, 7, 0.9)

    rounded_fill(
        x,
        panel_y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            panel_y,
            w,
            panel_h
        )

    for i, option in ipairs(AIM_PARTS) do
        local iy =
            panel_y
            + (i - 1) * item_h

        -- Only show an option after that section of the dropdown has unfolded.
        local item_reveal =
            clamp(
                (visible_h - (i - 1) * item_h)
                / item_h,
                0,
                1
            )

        if item_reveal > 0.12 then
            local item_hot =
                item_reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            if option == S.aim_target_part then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "aim_part_option:" .. tostring(option),
                    item_hot,
                    option == S.aim_target_part and C.text or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.aim_part_dropdown_open
            then
                S.aim_target_part = option
                A.aim_part_dropdown_open = false
                return true
            end
        end
    end

    return panel_hot
end

local function draw_aim_settings_popup(
    mx,
    my,
    clicked,
    lmb,
    rmb_clicked,
    dots_x,
    dots_y
)
    local raw_anim =
        aim_settings_step_anim()

    if raw_anim <= 0.001
        and not A.aim_settings_open
    then
        A.aim_part_dropdown_open = false
        A.aim_part_dropdown_anim = 0
        return
    end

    -- Fade the WHOLE popup together with the retract animation.
    -- This fixes the "it has already moved away but stays visible" look.
    local parent_menu_alpha = MENU_RENDER_ALPHA

    local popup_fade =
        ease_out_cubic(
            clamp(raw_anim, 0, 1)
        )

    MENU_RENDER_ALPHA =
        parent_menu_alpha
        * popup_fade

    -- Different visual easing for opening/closing.
    -- Opening pushes outward; closing retracts cleanly back into the Aimbot row.
    local anim

    if A.aim_settings_open then
        anim =
            ease_out_cubic(raw_anim)
    else
        anim =
            ease_in_out_cubic(raw_anim)
    end

    local pw = 300
    local ph = 130

    local base_px =
        dots_x
        - pw
        + 28

    local base_py =
        dots_y
        + 31

    -- Rebuilt motion:
    -- at 0 the popup sits close to the Aimbot row,
    -- at 1 it is fully extended below it.
    -- Popup stays anchored and full-sized; only its alpha animates.
    local px = snap(base_px)
    local py = snap(base_py)
    local shell_h = ph

    local interactive =
        raw_anim > 0.96
        and A.aim_settings_open

    local ui_clicked =
        clicked
        and interactive

    FALLEN_POPUP_GLOW(px, py, pw, shell_h, 11, 1)

    rounded_fill(
        px,
        py,
        pw,
        shell_h,
        11,
        C.group_box_bg
    )

    -- Hide deeper controls progressively while retracting so they don't
    -- visually "hang" outside the shrinking shell.
    local details_visible =
        raw_anim > 0.001

    text(
        px + 13,
        py + 12,
        "Aimbot settings",
        C.text
    )

    if shell_h > 39 then
        line(
            px + 12,
            py + 34,
            px + pw - 12,
            py + 34,
            C.divider,
            1
        )
    end

    if details_visible then
        -- Bind key and mode moved to RMB on the Aimbot function row.

        -- Max Distance
        line(px + 12, py + 39, px + pw - 12, py + 39, C.divider, 1)
        if shell_h > 78 then
            slider_row(
                mx,
                my,
                ui_clicked,
                lmb,
                px + 8,
                py + 39,
                pw - 16,
                "Max Distance",
                "aim_max_dist",
                50,
                3000,
                "int"
            )

            line(
                px + 12,
                py + 79,
                px + pw - 12,
                py + 79,
                C.divider,
                1
            )
        end

        -- Body Part row with a REAL dropdown.
        if shell_h > 112 then
            local row_x = px + 8
            local row_y = py + 80
            local row_w = pw - 16

            row_hover(
                mx,
                my,
                row_x,
                row_y,
                row_w,
                41
            )

            text(
                row_x + 13,
                row_y + 14,
                "Body Part",
                C.text
            )

            local field_w = 142
            local field_h = 25
            local field_x = row_x + row_w - field_w - 4
            local field_y = row_y + 8

            local field_hot =
                hover(
                    mx,
                    my,
                    field_x,
                    field_y,
                    field_w,
                    field_h
                )

            rounded_fill(
                field_x,
                field_y,
                field_w,
                field_h,
                6,
                field_hot
                    and { 0.110, 0.115, 0.135, 1 }
                    or C.toggle_off
            )

            text(
                field_x + 10,
                field_y + 7,
                tostring(S.aim_target_part or "Head"),
                C.text
            )

            text(
                field_x + field_w - 18,
                field_y + 7,
                A.aim_part_dropdown_open and "^" or "v",
                C.text_dim
            )

            if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
                    ui_clicked,
                    "aim_part_dropdown_open"
                )
                and field_hot
            then
                A.aim_part_dropdown_open =
                    not A.aim_part_dropdown_open

                if A.aim_part_dropdown_open then
                    numeric_stop(true)
                end
            end

            local dropdown_y =
                field_y
                + field_h
                + 5

            local dropdown_hot =
                draw_aim_part_dropdown(
                    mx,
                    my,
                    ui_clicked,
                    field_x,
                    dropdown_y,
                    field_w
                )

            local popup_hot =
                hover(
                    mx,
                    my,
                    px,
                    py,
                    pw,
                    shell_h
                )

            local dots_hot =
                hover(
                    mx,
                    my,
                    dots_x,
                    dots_y,
                    27,
                    25
                )

    -- Remains open until LMB on the same three-dots control.

            MENU_RENDER_ALPHA = parent_menu_alpha
            return
        end
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            shell_h
        )

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    -- Remains open until LMB on the same three-dots control.

    MENU_RENDER_ALPHA = parent_menu_alpha
end

function FALLEN_SILENT_FOV_SETTINGS_STEP_ANIM()
    local now =
        tick()

    if A.silent_fov_settings_last_t == nil then
        A.silent_fov_settings_last_t =
            now
    end

    local dt =
        clamp(
            now - A.silent_fov_settings_last_t,
            0,
            0.05
        )

    A.silent_fov_settings_last_t =
        now

    local target =
        A.silent_fov_settings_open
        and 1
        or 0

    local speed = 14

    A.silent_fov_settings_anim =
        exp_chase(
            A.silent_fov_settings_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.silent_fov_settings_anim or 0) < 0.018
    then
        A.silent_fov_settings_anim =
            0
    elseif target == 1
        and (A.silent_fov_settings_anim or 0) > 0.992
    then
        A.silent_fov_settings_anim =
            1
    end

    return
        clamp(
            A.silent_fov_settings_anim or 0,
            0,
            1
        )
end


function FALLEN_DRAW_FOV_SETTINGS_POPUP(
    mx,
    my,
    clicked,
    lmb,
    dots_x,
    dots_y
)
    local raw_anim =
        FALLEN_FOV_SETTINGS_STEP_ANIM()

    if raw_anim <= 0.001
        and not A.fov_settings_open
    then
        return
    end

    local parent_menu_alpha = MENU_RENDER_ALPHA

    local popup_fade =
        ease_out_cubic(
            clamp(raw_anim, 0, 1)
        )

    MENU_RENDER_ALPHA =
        parent_menu_alpha
        * popup_fade

    local anim

    if A.fov_settings_open then
        anim =
            ease_out_cubic(raw_anim)
    else
        anim =
            ease_in_out_cubic(raw_anim)
    end

    local pw = 300
    local nested_glow = fallen_nested_amount(
        "aim_fov:glow", S.aim_fov_glow_enabled == true)
    local ph = 125 + 81 * nested_glow

    local base_px =
        dots_x
        - pw
        + 28

    local base_py =
        dots_y
        + 31

    -- Popup stays anchored and full-sized; only its alpha animates.
    local px = snap(base_px)
    local py = snap(base_py)
    local shell_h = ph

    local interactive =
        raw_anim > 0.96
        and A.fov_settings_open

    local ui_clicked =
        clicked
        and interactive

    FALLEN_POPUP_GLOW(px, py, pw, shell_h, 11, 1)

    rounded_fill(
        px,
        py,
        pw,
        shell_h,
        11,
        C.group_box_bg
    )

    local details_visible =
        raw_anim > 0.001

    text(
        px + 13,
        py + 12,
        "FOV settings",
        C.text
    )

    if shell_h > 39 then
        line(
            px + 12,
            py + 34,
            px + pw - 12,
            py + 34,
            C.divider,
            1
        )
    end

    if details_visible then
        local row_x, row_w = px + 8, pw - 16
        local glow_y = py + 35
        local swatch_x = px + pw - 42
        local swatch_y = glow_y + 11
        local swatch_s = 18
        local swatch_hot = hover(mx, my,
            swatch_x, swatch_y, swatch_s, swatch_s)

        -- Main toggle stays visible; its children are conditional.
        toggle_row(mx, my, ui_clicked and not swatch_hot,
            row_x, glow_y, row_w, "Glow", "aim_fov_glow_enabled", false)
        color_preview(swatch_x, swatch_y, swatch_s, swatch_s,
            FALLEN_FOV_GLOW_COLOR())
        if ui_clicked and swatch_hot then
            fallen_open_color_at("aim_fov_glow", swatch_x, swatch_y, swatch_s)
        end
        line(px + 12, glow_y + 40, px + pw - 12,
            glow_y + 40, C.divider, 1)

        local nested_row = 41 * nested_glow
        local saved_alpha = MENU_RENDER_ALPHA
        if nested_glow > 0.015 then
            MENU_RENDER_ALPHA = saved_alpha * fallen_nested_alpha(nested_glow)
            local can_edit = ui_clicked and nested_glow > 0.96
            slider_row(mx, my, can_edit,
                lmb and nested_glow > 0.96,
                row_x + 13, py + 76, row_w - 13,
                "Strength", "aim_fov_glow_strength", 0, 100, "int")
            line(px + 12, py + 75 + nested_row,
                px + pw - 12, py + 75 + nested_row, C.divider, 1)
            slider_row(mx, my, can_edit,
                lmb and nested_glow > 0.96,
                row_x + 13, py + 76 + nested_row, row_w - 13,
                "Spread", "aim_fov_glow_spread", 1, 12, "int")
            MENU_RENDER_ALPHA = saved_alpha
        end

        local filled_y = py + 76 + 2 * nested_row
        line(px + 12, filled_y - 1, px + pw - 12,
            filled_y - 1, C.divider, 1)
        toggle_row(mx, my, ui_clicked,
            row_x, filled_y, row_w,
            "Filled FOV", "aim_fov_filled", false)

        if not S.aim_fov_glow_enabled
            and (A.active_slider == "aim_fov_glow_strength"
                or A.active_slider == "aim_fov_glow_spread")
        then
            A.active_slider = nil
        end
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            shell_h
        )

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    -- Remains open until LMB on the same three-dots control.

    MENU_RENDER_ALPHA = parent_menu_alpha
end


function FALLEN_DRAW_SILENT_FOV_SETTINGS_POPUP(
    mx,
    my,
    clicked,
    lmb,
    dots_x,
    dots_y
)
    local raw_anim =
        FALLEN_SILENT_FOV_SETTINGS_STEP_ANIM()

    if raw_anim <= 0.001
        and not A.silent_fov_settings_open
    then
        return
    end

    local parent_menu_alpha =
        MENU_RENDER_ALPHA

    local popup_fade =
        ease_out_cubic(
            clamp(
                raw_anim,
                0,
                1
            )
        )

    MENU_RENDER_ALPHA =
        parent_menu_alpha
        * popup_fade

    local anim =
        A.silent_fov_settings_open
        and ease_out_cubic(raw_anim)
        or ease_in_out_cubic(raw_anim)

    local pw = 300
    local nested_glow = fallen_nested_amount(
        "silent_fov:glow", S.silent_fov_glow_enabled == true)
    local ph = 125 + 81 * nested_glow

    local base_px =
        dots_x
        - pw
        + 28

    local base_py =
        dots_y
        + 31

    -- Popup stays anchored and full-sized; only its alpha animates.
    local px = snap(base_px)
    local py = snap(base_py)
    local shell_h = ph

    local interactive =
        raw_anim > 0.96
        and A.silent_fov_settings_open

    local ui_clicked =
        clicked
        and interactive

    FALLEN_POPUP_GLOW(
        px,
        py,
        pw,
        shell_h,
        11,
        1
    )

    rounded_fill(
        px,
        py,
        pw,
        shell_h,
        11,
        C.group_box_bg
    )

    local details_visible =
        raw_anim > 0.001

    text(
        px + 13,
        py + 12,
        "Silent FOV settings",
        C.text
    )

    if shell_h > 39 then
        line(
            px + 12,
            py + 34,
            px + pw - 12,
            py + 34,
            C.divider,
            1
        )
    end

    if details_visible then
        local row_x, row_w = px + 8, pw - 16
        local glow_y = py + 35
        local swatch_x = px + pw - 42
        local swatch_y = glow_y + 11
        local swatch_s = 18
        local swatch_hot = hover(mx, my,
            swatch_x, swatch_y, swatch_s, swatch_s)

        -- Main toggle stays visible; its children are conditional.
        toggle_row(mx, my, ui_clicked and not swatch_hot,
            row_x, glow_y, row_w, "Glow", "silent_fov_glow_enabled", false)
        color_preview(swatch_x, swatch_y, swatch_s, swatch_s,
            FALLEN_SILENT_FOV_GLOW_COLOR())
        if ui_clicked and swatch_hot then
            fallen_open_color_at("silent_fov_glow", swatch_x, swatch_y, swatch_s)
        end
        line(px + 12, glow_y + 40, px + pw - 12,
            glow_y + 40, C.divider, 1)

        local nested_row = 41 * nested_glow
        local saved_alpha = MENU_RENDER_ALPHA
        if nested_glow > 0.015 then
            MENU_RENDER_ALPHA = saved_alpha * fallen_nested_alpha(nested_glow)
            local can_edit = ui_clicked and nested_glow > 0.96
            slider_row(mx, my, can_edit,
                lmb and nested_glow > 0.96,
                row_x + 13, py + 76, row_w - 13,
                "Strength", "silent_fov_glow_strength", 0, 100, "int")
            line(px + 12, py + 75 + nested_row,
                px + pw - 12, py + 75 + nested_row, C.divider, 1)
            slider_row(mx, my, can_edit,
                lmb and nested_glow > 0.96,
                row_x + 13, py + 76 + nested_row, row_w - 13,
                "Spread", "silent_fov_glow_spread", 1, 12, "int")
            MENU_RENDER_ALPHA = saved_alpha
        end

        local filled_y = py + 76 + 2 * nested_row
        line(px + 12, filled_y - 1, px + pw - 12,
            filled_y - 1, C.divider, 1)
        toggle_row(mx, my, ui_clicked,
            row_x, filled_y, row_w,
            "Filled FOV", "silent_fov_filled", false)

        if not S.silent_fov_glow_enabled
            and (A.active_slider == "silent_fov_glow_strength"
                or A.active_slider == "silent_fov_glow_spread")
        then
            A.active_slider = nil
        end
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            shell_h
        )

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    -- LMB on the three dots opens/closes; outside clicks do not dismiss.
    -- Remains open until LMB on the same three-dots control.

    MENU_RENDER_ALPHA =
        parent_menu_alpha
end


function FALLEN_SILENT_PART_DROPDOWN_STEP()
    local now = tick()

    if A.silent_part_dropdown_last_t == nil then
        A.silent_part_dropdown_last_t =
            now
    end

    local dt =
        clamp(
            now - A.silent_part_dropdown_last_t,
            0,
            0.05
        )

    A.silent_part_dropdown_last_t =
        now

    local target =
        A.silent_part_dropdown_open
        and 1
        or 0

    local speed =
        target > (A.silent_part_dropdown_anim or 0)
        and 16
        or 12

    A.silent_part_dropdown_anim =
        exp_chase(
            A.silent_part_dropdown_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.silent_part_dropdown_anim or 0)
        - target
    ) < 0.0015 then
        A.silent_part_dropdown_anim =
            target
    end

    return
        clamp(
            A.silent_part_dropdown_anim or 0,
            0,
            1
        )
end


function FALLEN_DRAW_SILENT_PART_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local raw =
        FALLEN_SILENT_PART_DROPDOWN_STEP()

    if raw <= 0.004
        and not A.silent_part_dropdown_open
    then
        return false
    end

    local options = {
        "Head",
        "Torso",
        "Closest",
    }

    local item_h = 27

    local full_h =
        #options
        * item_h

    -- Same real downward unfold used by Settings dropdowns.
    local visible_h =
        full_h
        * ease_out_cubic(raw)

    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(
        x,
        y,
        w,
        panel_h,
        7,
        0.95
    )

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy =
            y
            + (i - 1)
            * item_h

        local reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(
                    S.silent_target_part
                    or "Head"
                )
                == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 3,
                    3,
                    item_h - 6,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "silent_part_option:"
                        .. tostring(option),
                    item_hot,
                    selected
                        and C.text
                        or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.silent_part_dropdown_open
            then
                S.silent_target_part =
                    option

                if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function" then
                    FALLEN_SILENT_UI_VALUE_CHANGED(
                        "silent_target_part",
                        option
                    )
                end

                A.silent_part_dropdown_open =
                    false

                return true
            end
        end
    end

    return panel_hot
end


function FALLEN_DRAW_SILENT_AIM_PAGE(
    mx,
    my,
    clicked,
    lmb,
    rmb_clicked,
    cx,
    cy,
    cw
)
    if A.silent_distance_page_seen ~= true then
        A.silent_distance_force_sync =
            true

        FALLEN_SILENT_SYNC_UI_FROM_LIVE()

        A.silent_distance_force_sync =
            false

        A.silent_distance_page_seen =
            true
    end

    local gap = 16
    local left_w =
        math.floor(
            cw * 0.49
        )

    local right_w =
        cw
        - left_w
        - gap

    local lx = cx
    local rx =
        cx
        + left_w
        + gap

    -- =====================================================
    -- MAIN
    -- =====================================================
    section_title(
        lx,
        cy,
        "MAIN"
    )

    card(
        lx,
        cy + 25,
        left_w,
        179,
        11
    )

    toggle_row(
        mx,
        my,
        clicked,
        lx,
        cy + 32,
        left_w,
        "Enabled",
        "silent_enabled",
        false
    )

    if rmb_clicked and hover(mx, my, lx, cy + 32, left_w, 41) then
        FALLEN_BIND_CONTEXT_OPEN("silent", lx + 16, cy + 72)
    end

    line(
        lx + 12,
        cy + 72,
        lx + left_w - 12,
        cy + 72,
        C.divider,
        1
    )

    toggle_row(
        mx,
        my,
        clicked,
        lx,
        cy + 73,
        left_w,
        "Team Check",
        "silent_team_check",
        false
    )

    line(
        lx + 12,
        cy + 113,
        lx + left_w - 12,
        cy + 113,
        C.divider,
        1
    )

    toggle_row(
        mx,
        my,
        clicked,
        lx,
        cy + 114,
        left_w,
        "Sticky Aim",
        "silent_sticky_aim",
        false
    )

    line(
        lx + 12,
        cy + 154,
        lx + left_w - 12,
        cy + 154,
        C.divider,
        1
    )

    toggle_row(
        mx,
        my,
        clicked,
        lx,
        cy + 155,
        left_w,
        "Magic Bullet",
        "silent_magic_bullet",
        false
    )

    -- Silent keybind is edited via RMB on the Enabled function row.

    -- =====================================================
    -- SELECTION
    -- =====================================================
    section_title(
        rx,
        cy,
        "SELECTION"
    )

    card(
        rx,
        cy + 25,
        right_w,
        171,
        11
    )

    slider_row(
        mx,
        my,
        clicked,
        lmb,
        rx,
        cy + 32,
        right_w,
        "Max Distance",
        "silent_max_dist",
        50,
        3000,
        "int"
    )

    line(
        rx + 12,
        cy + 72,
        rx + right_w - 12,
        cy + 72,
        C.divider,
        1
    )

    local part_row_x =
        rx

    local part_row_y =
        cy + 73

    local part_row_w =
        right_w

    row_hover(
        mx,
        my,
        part_row_x,
        part_row_y,
        part_row_w,
        41
    )

    text(
        part_row_x + 13,
        part_row_y + 14,
        "Hit Part",
        C.text
    )

    local field_w = 130
    local field_h = 25

    local field_x =
        part_row_x
        + part_row_w
        - field_w
        - 12

    local field_y =
        part_row_y
        + 8

    local field_hot =
        hover(
            mx,
            my,
            field_x,
            field_y,
            field_w,
            field_h
        )

    rounded_fill(
        field_x,
        field_y,
        field_w,
        field_h,
        6,
        field_hot
            and { 0.110, 0.115, 0.135, 1 }
            or C.toggle_off
    )

    text(
        field_x + 10,
        field_y + 7,
        tostring(
            S.silent_target_part
            or "Head"
        ),
        C.text
    )

    text(
        field_x + field_w - 18,
        field_y + 7,
        A.silent_part_dropdown_open
            and "^"
            or "v",
        C.text_dim
    )

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "silent_part_dropdown_open"
        )
        and field_hot
    then
        A.silent_part_dropdown_open =
            not A.silent_part_dropdown_open

        numeric_stop(true)
        A.active_slider = nil
    end

    local dropdown_y =
        field_y
        + field_h
        + 5

    line(
        rx + 12,
        cy + 113,
        rx + right_w - 12,
        cy + 113,
        C.divider,
        1
    )

    -- Silent FOV: own toggle / size / color / glow popup.
    local silent_fov_dots_x =
        rx + right_w - 79

    local silent_fov_dots_y =
        cy + 122

    local silent_fov_dots_hot =
        hover(
            mx,
            my,
            silent_fov_dots_x,
            silent_fov_dots_y,
            27,
            25
        )

    local silent_fov_row_hot =
        hover(
            mx,
            my,
            rx,
            cy + 114,
            right_w,
            41
        )

    -- LMB only changes the checkbox.
    -- It explicitly does NOT open the settings popup.
    local silent_swatch_x = rx + right_w - 111
    local silent_swatch_y = cy + 125
    local silent_swatch_s = 18
    local silent_swatch_hot = hover(mx, my,
        silent_swatch_x, silent_swatch_y, silent_swatch_s, silent_swatch_s)

    toggle_row(
        mx,
        my,
        clicked
            and not silent_swatch_hot
            and not silent_fov_dots_hot
            and not A.silent_fov_settings_open,
        rx,
        cy + 114,
        right_w,
        "FOV Enabled",
        "silent_fov_enabled",
        true
    )

    -- LMB on the same three dots toggles this popup.
    if clicked
        and silent_fov_dots_hot
    then
        A.silent_fov_settings_open =
            not A.silent_fov_settings_open

        A.fov_settings_open =
            false

        A.aim_settings_open =
            false

        A.silent_part_dropdown_open =
            false

        numeric_stop(true)
    end

    line(
        rx + 12,
        cy + 154,
        rx + right_w - 12,
        cy + 154,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        clicked
            and not A.silent_fov_settings_open,
        lmb,
        rx,
        cy + 155,
        right_w,
        "FOV Size",
        "silent_fov",
        10,
        600,
        "int"
    )

    -- Color preview shares the FOV Enabled row.
    color_preview(silent_swatch_x, silent_swatch_y,
        silent_swatch_s, silent_swatch_s, FALLEN_SILENT_FOV_COLOR())

    if clicked
        and not A.silent_fov_settings_open
        and hover(
            mx,
            my,
            silent_swatch_x,
            silent_swatch_y,
            silent_swatch_s,
            silent_swatch_s
        )
    then
        FALLEN_COLOR_INPUT_STOP(true)

        local prefix =
            "silent_fov"

        if A.world_color_picker_open
            and A.world_color_picker_key == prefix
        then
            A.world_color_picker_open =
                false

            A.world_color_picker_drag =
                nil
        else
            A.world_color_picker_key =
                prefix

            A.world_color_picker_open =
                true

            A.world_color_picker_drag =
                nil

            A.world_color_picker_anchor_x =
                FALLEN_UI_X(
                    silent_swatch_x
                )

            A.world_color_picker_anchor_y =
                FALLEN_UI_Y(
                    silent_swatch_y
                )

            A.world_color_picker_anchor_w =
                FALLEN_UI_LEN(
                    silent_swatch_s
                )

            A.world_color_picker_anchor_h =
                FALLEN_UI_LEN(
                    silent_swatch_s
                )
        end

        numeric_stop(true)
    end

    -- Draw the dropdown last so it unfolds over the rows below it.
    local dropdown_hot =
        FALLEN_DRAW_SILENT_PART_DROPDOWN(
            mx,
            my,
            clicked,
            field_x,
            dropdown_y,
            field_w
        )

    -- Click outside closes it, exactly like a normal settings dropdown.
    if clicked
        and A.silent_part_dropdown_open
        and not field_hot
        and not dropdown_hot
    then
        A.silent_part_dropdown_open =
            false
    end

    FALLEN_DRAW_SILENT_FOV_SETTINGS_POPUP(
        mx,
        my,
        clicked,
        lmb,
        silent_fov_dots_x,
        silent_fov_dots_y
    )
end


local function draw_aimbot_page(
    mx, my, clicked, lmb, rmb_clicked, cx, cy, cw
)
    local recoil_clicked =
        clicked
        and not FALLEN_ANY_DROPDOWN_MODAL_ACTIVE()

    local box_w = math.min(cw, math.max(320, math.floor(cw * 0.56)))

    section_title(cx, cy, "Recoil Control")
    card(cx, cy + 25, box_w, 225, 11)
    toggle_row(mx, my, recoil_clicked,
        cx, cy + 31, box_w, "Recoil Control", "rcs_enabled", false)
    line(cx + 12, cy + 71, cx + box_w - 12, cy + 71, C.divider, 1)
    slider_row(mx, my, recoil_clicked, lmb,
        cx, cy + 72, box_w, "Strength %", "rcs_strength", 0, 100, "int")
    line(cx + 12, cy + 112, cx + box_w - 12, cy + 112, C.divider, 1)
    toggle_row(mx, my, recoil_clicked,
        cx, cy + 113, box_w, "Sideways Control", "rcs_sideways", false)
    line(cx + 12, cy + 153, cx + box_w - 12, cy + 153, C.divider, 1)
    slider_row(mx, my, recoil_clicked, lmb,
        cx, cy + 154, box_w, "Smooth %", "rcs_smooth", 0, 100, "int")
    line(cx + 12, cy + 194, cx + box_w - 12, cy + 194, C.divider, 1)
    slider_row(mx, my, recoil_clicked, lmb,
        cx, cy + 195, box_w, "Humanize %", "rcs_humanize", 0, 100, "int")
    text(cx + 13, cy + 234,
        "RCS: " .. tostring(_G.FALLEN_RCS_STATUS or "initializing"), C.text_dim)
end

-- =========================================================
-- Visuals / Resource ESP page
-- =========================================================

local WORLD_UI_ITEMS = {
    {
        id = "stone_node",
        key = "world_stone_node",
        label = "Stone Node",
        color = { 0.55, 0.55, 0.55, 1 },
        -- Stone icon only.
        -- M3 worked in the diagnostic: ?format=original is primary.
        -- M5 also worked, so the known-good revision URL is the fallback.
        direct_urls = {
            "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
            "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest/scale-to-width-down/50?cb=20150405123145",
            "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png",
        },
    },
    {
        id = "metal_node",
        key = "world_metal_node",
        label = "Metal Node",
        color = { 0.70, 0.55, 0.35, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png/revision/latest?cb=20151106060814",
            "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png/revision/latest/scale-to-width-down/50?cb=20151106060814",
            "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png",
        },
    },
    {
        id = "phosphate_node",
        key = "world_phosphate_node",
        label = "Phosphate Node",
        color = { 0.25, 0.85, 0.25, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
            "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest/scale-to-width-down/50?cb=20151106061904",
            "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png",
        },
    },
    {
        id = "wool_plant",
        key = "world_wool_plant",
        label = "Wool Plant",
        color = { 0.90, 0.90, 0.90, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/play-rust/images/f/f7/Cloth_icon.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/play-rust/images/f/f7/Cloth_icon.png/revision/latest?cb=20151106071629",
            "https://static.wikia.nocookie.net/play-rust/images/f/f7/Cloth_icon.png/revision/latest/scale-to-width-down/50?cb=20151106071629",
            "https://static.wikia.nocookie.net/play-rust/images/f/f7/Cloth_icon.png",
        },
    },
    {
        id = "corn_plant",
        key = "world_corn_plant",
        label = "Corn Plant",
        color = { 1.00, 0.90, 0.25, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Corn.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Corn.png/revision/latest?cb=20250108134637",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Corn.png",
        },
    },
    {
        id = "tomato_plant",
        key = "world_tomato_plant",
        label = "Tomato Plant",
        color = { 1.00, 0.30, 0.30, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png/revision/latest?cb=20250108164012",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png/revision/latest/scale-to-width-down/55?cb=20250108164012",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png",
        },
    },
    {
        id = "pumpkin_plant",
        key = "world_pumpkin_plant",
        label = "Pumpkin Plant",
        color = { 1.00, 0.50, 0.10, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png/revision/latest?cb=20250108163605",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png/revision/latest/scale-to-width-down/55?cb=20250108163605",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png",
        },
    },
    {
        id = "lemon_plant",
        key = "world_lemon_plant",
        label = "Lemon Plant",
        color = { 1.00, 1.00, 0.30, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png/revision/latest?cb=20250108163730",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png/revision/latest/scale-to-width-down/55?cb=20250108163730",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png",
        },
    },
    {
        id = "raspberry_plant",
        key = "world_raspberry_plant",
        label = "Raspberry Plant",
        color = { 0.90, 0.20, 0.50, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest?cb=20250108163842",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest/scale-to-width-down/55?cb=20250108163842",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png",
        },
    },
    {
        id = "blueberry_plant",
        key = "world_blueberry_plant",
        label = "Blueberry Plant",
        color = { 0.30, 0.35, 1.00, 1 },
        direct_urls = {
            "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest?format=original",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest?cb=20250108163924",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest/scale-to-width-down/55?cb=20250108163924",
            "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png",
        },
    },
}

local WORLD_UI_BY_ID = {}

for _, item in ipairs(WORLD_UI_ITEMS) do
    WORLD_UI_BY_ID[item.id] = item
end

local function world_color_prefix(id)
    return "world_color_" .. tostring(id)
end


local function world_color_from_prefix(prefix)
    local h = tonumber(S[prefix .. "_h"]) or 0
    local s = tonumber(S[prefix .. "_s"]) or 0
    local v = tonumber(S[prefix .. "_v"]) or 1
    local a = clamp((tonumber(S[prefix .. "_alpha"]) or 100) / 100, 0, 1)

    A.world_color_cache = A.world_color_cache or {}
    local cached = A.world_color_cache[prefix]

    if cached
        and cached.h == h
        and cached.s == s
        and cached.v == v
        and cached.a == a
    then
        return cached.color
    end

    local r, g, b = hsv_to_rgb(h, s, v)
    local color = { r, g, b, a }

    A.world_color_cache[prefix] = {
        h = h,
        s = s,
        v = v,
        a = a,
        color = color,
    }

    return color
end

local function world_item_color(item)
    if not item or not item.id then
        return { 1, 1, 1, 1 }
    end

    return
        world_color_from_prefix(
            world_color_prefix(item.id)
        )
end

local function world_square_swatch(x, y, size, c)
    fallen_color_swatch(x, y, size, size, c)
end

local function resource_toggle_row(
    mx,
    my,
    clicked,
    x,
    y,
    w,
    item
)
    local h = 41
    local hot = row_hover(mx, my, x, y, w, h)
    if hot then
        rounded_fill(x + 5, y + 4, w - 10, h - 8, 5, C.button_hovered)
    end

    local c =
        world_item_color(
            item
        )

    local key = item.key

    -- Reuse exactly the Settings checkmark/text animation.
    fallen_draw_settings_check(x, y, item.label, key, hot)

    -- Compact Neverlose-like checklist: check at left, color at far right.
    local swatch_s = 18
    local swatch_x = x + w - swatch_s - 12
    local swatch_y = y + 11
    local swatch_hot = hover(mx, my,
        swatch_x, swatch_y, swatch_s, swatch_s)
    world_square_swatch(swatch_x, swatch_y, swatch_s, c)

    if clicked and swatch_hot then
        local prefix =
            world_color_prefix(
                item.id
            )

        FALLEN_COLOR_INPUT_STOP(true)

        if A.world_color_picker_open
            and A.world_color_picker_key == prefix
        then
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
        else
            A.world_color_picker_key = prefix
            A.world_color_picker_open = true
            A.world_color_picker_drag = nil
            A.fov_picker_open = false
            A.fov_picker_drag = nil
        end

        A.world_color_picker_anchor_x =
            FALLEN_UI_X(swatch_x)

        A.world_color_picker_anchor_y =
            FALLEN_UI_Y(swatch_y)

        A.world_color_picker_anchor_w =
            FALLEN_UI_LEN(swatch_s)

        A.world_color_picker_anchor_h =
            FALLEN_UI_LEN(swatch_s)

        if numeric_stop then
            numeric_stop(true)
        end

        return
    end

    if clicked and hot then
        S[key] = not S[key]

        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end

end


local function world_settings_step_anim()
    local now = tick()

    if A.world_settings_last_t == nil then
        A.world_settings_last_t = now
    end

    local dt =
        clamp(
            now - A.world_settings_last_t,
            0,
            0.05
        )

    A.world_settings_last_t = now

    local target =
        A.world_settings_open
        and 1
        or 0

    -- Slightly slower than Aimbot popup by request.
    local speed = 14

    A.world_settings_anim =
        exp_chase(
            A.world_settings_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.world_settings_anim or 0) < 0.018
    then
        A.world_settings_anim = 0
    elseif target == 1
        and (A.world_settings_anim or 0) > 0.992
    then
        A.world_settings_anim = 1
    end

    return
        clamp(
            A.world_settings_anim or 0,
            0,
            1
        )
end

local function draw_world_color_picker(mx, my, clicked, lmb)

    local now = tick()

    if A.world_color_picker_last_t == nil then
        A.world_color_picker_last_t = now
    end

    local dt =
        clamp(
            now - A.world_color_picker_last_t,
            0,
            0.05
        )

    A.world_color_picker_last_t = now

    local target =
        A.world_color_picker_open
        and 1
        or 0

    local speed =
        target > (A.world_color_picker_anim or 0)
        and 13.0
        or 10.0

    A.world_color_picker_anim =
        exp_chase(
            A.world_color_picker_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.world_color_picker_anim or 0) < 0.012
    then
        A.world_color_picker_anim = 0
        A.world_color_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        return
    end

    if not A.world_color_picker_key then
        return
    end

    local anim =
        clamp(
            A.world_color_picker_anim or 0,
            0,
            1
        )

    local ease = smooth01(anim)

    local prefix =
        A.world_color_picker_key

    local anchor_x =
        tonumber(A.world_color_picker_anchor_x)
        or mx
        or 0

    local anchor_y =
        tonumber(A.world_color_picker_anchor_y)
        or my
        or 0

    -- All color previews use the same compact square geometry.
    local anchor_w = 18
    local anchor_h = 18

    local pw = 230
    local ph = 322

    local dims = nil
    pcall(function()
        dims = ScreenSize()
    end)

    local screen_w =
        dims
        and tonumber(dims.Width or dims.X)
        or 1920

    local screen_h =
        dims
        and tonumber(dims.Height or dims.Y)
        or 1080

    local gap = 12

    local left_px =
        anchor_x
        - pw
        - gap

    local right_px =
        anchor_x
        + anchor_w
        + gap

    local px = nil

    if left_px >= 8 then
        px = left_px
    elseif right_px + pw <= screen_w - 8 then
        px = right_px
    else
        px =
            clamp(
                anchor_x - pw * 0.5,
                8,
                math.max(8, screen_w - pw - 8)
            )
    end

    local py =
        clamp(
            anchor_y - 14,
            8,
            math.max(8, screen_h - ph - 8)
        )

    local attach_x =
        px < anchor_x
        and (px + pw)
        or px

    px =
        px
        + (anchor_x - attach_x)
        * (1 - ease)
        * 0.10

    py =
        py
        + (anchor_y - py)
        * (1 - ease)
        * 0.06

    px = snap(px)
    py = snap(py)

    local parent_transform =
        MENU_UI_TRANSFORM_ACTIVE

    local parent_alpha =
        MENU_RENDER_ALPHA

    MENU_UI_TRANSFORM_ACTIVE = false

    MENU_RENDER_ALPHA =
        parent_alpha
        * ease

    FALLEN_POPUP_GLOW(
        px,
        py,
        pw,
        ph,
        12,
        ease
    )

    -- Stable popup dimensions and border from the first visible frame.
    rounded_outline(
        px,
        py,
        pw,
        ph,
        4,
        C.border,
        1,
        C.frame_inactive
    )

    text(
        px + 14,
        py + 10,
        "Color",
        C.text_dim
    )

    local pad = 14
    local sv_x = px + pad
    local sv_y = py + pad + 20
    local sv_w = pw - pad * 2
    local sv_h = 174

    local hue =
        tonumber(
            S[prefix .. "_h"]
        )
        or 0

    local smooth_w =
        math.max(
            1,
            math.floor(sv_w + 0.5)
        )

    local smooth_h =
        math.max(
            1,
            math.floor(sv_h + 0.5)
        )

    for xx = 0, smooth_w - 1, 3 do
        local step_w = math.min(3, smooth_w - xx)
        local sat =
            smooth_w > 1
            and (xx / (smooth_w - 1))
            or 0

        local r, g, b =
            hsv_to_rgb(
                hue,
                sat,
                1
            )

        fill(
            sv_x + xx,
            sv_y,
            step_w,
            smooth_h,
            { r, g, b, 1 }
        )
    end

    for yy = 0, smooth_h - 1, 3 do
        local step_h = math.min(3, smooth_h - yy)
        local black_alpha =
            smooth_h > 1
            and (yy / (smooth_h - 1))
            or 0

        if black_alpha > 0 then
            fill(
                sv_x,
                sv_y + yy,
                smooth_w,
                step_h,
                { 0, 0, 0, black_alpha }
            )
        end
    end

    local sv_hot =
        hover(
            mx,
            my,
            sv_x,
            sv_y,
            sv_w,
            sv_h
        )

    if clicked and sv_hot then
        FALLEN_COLOR_INPUT_STOP(true)
        A.world_color_picker_drag = "sv"
    end

    if A.world_color_picker_drag == "sv"
        and lmb
    then
        S[prefix .. "_s"] =
            clamp(
                (mx - FALLEN_UI_X(sv_x)) / FALLEN_UI_LEN(sv_w),
                0,
                1
            )

        S[prefix .. "_v"] =
            1
            - clamp(
                (my - FALLEN_UI_Y(sv_y)) / FALLEN_UI_LEN(sv_h),
                0,
                1
            )
    end

    local cursor_x =
        sv_x
        + clamp(
            tonumber(S[prefix .. "_s"]) or 0,
            0,
            1
        )
        * sv_w

    local cursor_y =
        sv_y
        + (
            1
            - clamp(
                tonumber(S[prefix .. "_v"]) or 1,
                0,
                1
            )
        )
        * sv_h

    circle(
        cursor_x + 1,
        cursor_y + 1,
        5,
        { 0, 0, 0, 0.25 },
        1
    )

    circle(
        cursor_x,
        cursor_y,
        5,
        C.text,
        2
    )

    local hue_y =
        sv_y
        + sv_h
        + 13

    local hue_h = 14

    local hue_width =
        math.max(
            1,
            math.floor(sv_w + 0.5)
        )

    for xx = 0, hue_width - 1, 3 do
        local step_w = math.min(3, hue_width - xx)
        local h0 =
            hue_width > 1
            and (xx / (hue_width - 1))
            or 0

        local r, g, b =
            hsv_to_rgb(
                h0,
                1,
                1
            )

        fill(
            sv_x + xx,
            hue_y,
            step_w,
            hue_h,
            { r, g, b, 1 }
        )
    end

    local hue_hot =
        hover(
            mx,
            my,
            sv_x,
            hue_y,
            sv_w,
            hue_h
        )

    if clicked and hue_hot then
        FALLEN_COLOR_INPUT_STOP(true)
        A.world_color_picker_drag = "hue"
    end

    if A.world_color_picker_drag == "hue"
        and lmb
    then
        S[prefix .. "_h"] =
            clamp(
                (mx - FALLEN_UI_X(sv_x)) / FALLEN_UI_LEN(sv_w),
                0,
                1
            )
    end

    local hue_x =
        sv_x
        + clamp(
            tonumber(S[prefix .. "_h"]) or 0,
            0,
            1
        )
        * sv_w

    local hr, hg, hb =
        hsv_to_rgb(
            clamp(
                tonumber(S[prefix .. "_h"]) or 0,
                0,
                1
            ),
            1,
            1
        )

    circle_fill(
        hue_x,
        hue_y + hue_h * 0.5,
        6,
        { hr, hg, hb, 1 }
    )

    -- Transparency slider restored.
    -- Alpha is ALSO mirrored in the last two HEX8 chars.
    local alpha_y =
        hue_y + 29

    local alpha_h = 14

    checker_strip(
        sv_x,
        alpha_y,
        sv_w,
        alpha_h
    )

    local current =
        world_color_from_prefix(
            prefix
        )

    local alpha_width =
        math.max(
            1,
            math.floor(sv_w + 0.5)
        )

    for xx = 0, alpha_width - 1, 3 do
        local step_w = math.min(3, alpha_width - xx)
        local a =
            alpha_width > 1
            and (xx / (alpha_width - 1))
            or 0

        fill(
            sv_x + xx,
            alpha_y,
            step_w,
            alpha_h,
            {
                current[1],
                current[2],
                current[3],
                a,
            }
        )
    end

    local alpha_hot =
        hover(
            mx,
            my,
            sv_x,
            alpha_y,
            sv_w,
            alpha_h
        )

    if clicked and alpha_hot then
        FALLEN_COLOR_INPUT_STOP(true)
        A.world_color_picker_drag = "alpha"
    end

    if A.world_color_picker_drag == "alpha"
        and lmb
    then
        S[prefix .. "_alpha"] =
            math.floor(
                clamp(
                    (mx - FALLEN_UI_X(sv_x)) / FALLEN_UI_LEN(sv_w),
                    0,
                    1
                )
                * 100
                + 0.5
            )
    end

    local alpha_x =
        sv_x
        + clamp(
            (tonumber(S[prefix .. "_alpha"]) or 100) / 100,
            0,
            1
        )
        * sv_w

    circle_fill(
        alpha_x,
        alpha_y + alpha_h * 0.5,
        6,
        current
    )

    circle(
        alpha_x,
        alpha_y + alpha_h * 0.5,
        6,
        C.text,
        1
    )

    -- No percentage text field; only HEX8 below the slider.
    local field_y =
        alpha_y + 29

    current =
        world_color_from_prefix(
            prefix
        )

    local hex =
        FALLEN_RGBA_HEX(
            current[1],
            current[2],
            current[3],
            current[4]
        )

    local hex_x = sv_x
    local hex_w = sv_w

    local hex_hot =
        hover(
            mx,
            my,
            hex_x,
            field_y,
            hex_w,
            31
        )

    local hex_focus =
        FALLEN_COLOR_INPUT_IS(
            "hex",
            prefix
        )

    rounded_fill(
        hex_x,
        field_y,
        hex_w,
        31,
        7,
        hex_focus
            and { 0.112, 0.118, 0.145, 1 }
            or (
                hex_hot
                and { 0.104, 0.108, 0.128, 1 }
                or { 0.095, 0.098, 0.112, 1 }
            )
    )

    if hex_focus then
        rounded_outline(
            hex_x,
            field_y,
            hex_w,
            31,
            7,
            alpha(C.accent, 0.72),
            1,
            { 0.112, 0.118, 0.145, 1 }
        )
    end

    text(
        hex_x + 10,
        field_y + 9,
        "HEX8",
        C.text_dim
    )

    local shown_hex =
        hex_focus
        and (
            "#"
            .. tostring(
                A.color_input.buffer
                or ""
            )
            .. (
                math.floor(tick() * 2) % 2 == 0
                and "|"
                or ""
            )
        )
        or hex

    text(
        hex_x + 56,
        field_y + 9,
        shown_hex,
        C.text
    )

    if clicked and hex_hot then
        A.world_color_picker_drag = nil

        FALLEN_COLOR_INPUT_START(
            "hex",
            prefix
        )
    end

    if not lmb then
        A.world_color_picker_drag = nil
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            ph
        )

    local swatch_hot =
        hover(
            mx,
            my,
            anchor_x,
            anchor_y,
            anchor_w,
            anchor_h
        )

    local interactive =
        A.world_color_picker_open
        and anim > 0.80

    if interactive
        and clicked
        and swatch_hot
    then
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
    elseif interactive
        and clicked
        and not popup_hot
        and not swatch_hot
    then
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
    end

    MENU_UI_TRANSFORM_ACTIVE =
        parent_transform

    MENU_RENDER_ALPHA =
        parent_alpha
end

-- Progressive nested settings in the World ESP three-dots panel.
-- Uses the existing S keys, so configs and runtime remain untouched.
-- Persist animation fractions independently from the saved config.
local function world_global_nested_progress()
    local now = tick()
    local icon_target = S.world_show_icons == true and 1 or 0
    local glow_target = (S.world_show_icons == true
        and S.world_icon_glow_enabled == true) and 1 or 0

    if A.world_nested_last_t == nil then
        A.world_nested_last_t = now
        A.world_nested_icons = icon_target
        A.world_nested_glow = glow_target
    end

    local dt = clamp(now - A.world_nested_last_t, 0, 0.05)
    A.world_nested_last_t = now
    A.world_nested_icons = exp_chase(
        A.world_nested_icons or 0, icon_target, 14, dt)
    A.world_nested_glow = exp_chase(
        A.world_nested_glow or 0, glow_target, 14, dt)

    if math.abs(A.world_nested_icons - icon_target) < 0.001 then
        A.world_nested_icons = icon_target
    end
    if math.abs(A.world_nested_glow - glow_target) < 0.001 then
        A.world_nested_glow = glow_target
    end

    return clamp(A.world_nested_icons, 0, 1),
        clamp(A.world_nested_glow, 0, 1)
end

local function draw_world_settings_popup(
    mx,
    my,
    clicked,
    lmb,
    dots_x,
    dots_y
)
    local raw =
        world_settings_step_anim()

    if raw <= 0.001
        and not A.world_settings_open
    then
        return
    end

    local group =
        tostring(
            A.world_settings_group
            or "global"
        )

    local is_global =
        group == "global"

    local is_nodes =
        group == "nodes"

    local is_plants =
        group == "plants"

    local is_bases =
        group == "bases"

    local is_drops =
        group == "drops"

    local is_bodybag =
        group == "bodybag"

    local is_grenade =
        group == "grenade"

    local title = "World ESP settings"
    local pw = 328
    local ph = 174
    local nested_icons, nested_glow = 0, 0

    if is_global then
        nested_icons, nested_glow = world_global_nested_progress()
        title = "World ESP settings"
        pw = 306
        -- 4 always-visible rows + 3 Show Icons children + 2 Glow children.
        -- The panel stays anchored, its content grows only when enabled.
        ph = 39 + 4 * 41 + 3 * 41 * nested_icons
            + 2 * 41 * nested_glow + 6
    elseif is_nodes then
        title = "Node ESP settings"
        ph = 43 + 3 * 41 + 8
    elseif is_plants then
        title = "Plant ESP settings"
        ph = 43 + 7 * 41 + 8
    elseif is_bases then
        title = "Base ESP settings"
        pw = 620
        ph = 43 + 11 * 41 + 8
    elseif is_drops then
        title = "Dropped Items settings"
        pw = 306
        ph = 92
    elseif is_bodybag then
        title = "Body Bag ESP settings"
        pw = 306
        ph = 92
    elseif is_grenade then
        title = "Visual Grenade settings"
        pw = 306
        ph = 92
    end

    local parent_alpha =
        MENU_RENDER_ALPHA

    local fade =
        ease_out_cubic(raw)

    MENU_RENDER_ALPHA =
        parent_alpha
        * fade

    local anim =
        A.world_settings_open
        and ease_out_cubic(raw)
        or ease_in_out_cubic(raw)

    local base_px =
        dots_x
        - pw
        + 28

    local base_py =
        dots_y
        + 31

    -- Popup stays anchored and full-sized; only its alpha animates.
    local px = snap(base_px)
    local py = snap(base_py)
    local shell_h = ph

    local interactive =
        raw > 0.96
        and A.world_settings_open

    local ui_clicked =
        clicked
        and interactive
        and not A.world_color_picker_open

    FALLEN_POPUP_GLOW(
        px,
        py,
        pw,
        shell_h,
        11,
        1
    )

    rounded_fill(
        px,
        py,
        pw,
        shell_h,
        11,
        C.group_box_bg
    )

    text(
        px + 13,
        py + 12,
        title,
        C.text
    )

    if shell_h > 39 then
        line(
            px + 12,
            py + 34,
            px + pw - 12,
            py + 34,
            C.divider,
            1
        )
    end

    -- =========================================================
    -- GLOBAL World ESP settings.
    -- Restores the complete old "Enable Resource ESP" settings.
    -- =========================================================
    if is_global then
        -- Top level: only the four basic settings are initially visible.
        -- When Show Icons is checked its children are unfolded below;
        -- Icon Glow has its own nested level.
        local row_x, row_w = px + 8, pw - 16
        local row_h = 41
        local y0 = py + 39

        local function separator(y)
            line(px + 12, y, px + pw - 12, y, C.divider, 1)
        end

        slider_row(mx, my, ui_clicked, lmb,
            row_x, y0, row_w, "Max Distance",
            "world_max_dist", 25, 2000, "int")
        separator(y0 + row_h - 1)

        toggle_row(mx, my, ui_clicked,
            row_x, y0 + row_h, row_w,
            "Show Names", "world_show_names", false)
        separator(y0 + 2 * row_h - 1)

        toggle_row(mx, my, ui_clicked,
            row_x, y0 + 2 * row_h, row_w,
            "Show Distance", "world_show_distance", false)
        separator(y0 + 3 * row_h - 1)

        local icons_y = y0 + 3 * row_h
        local icon_color_x = row_x + row_w - 33
        local icon_color_y = icons_y + 11
        local icon_color_hot = hover(mx, my,
            icon_color_x - 4, icon_color_y - 4, 26, 26)
        toggle_row(mx, my, ui_clicked and not icon_color_hot,
            row_x, icons_y, row_w,
            "Show Icons", "world_show_icons", false)
        world_square_swatch(icon_color_x, icon_color_y, 18,
            world_color_from_prefix("world_icon_border"))
        if ui_clicked and icon_color_hot then
            fallen_open_color_at("world_icon_border",
                icon_color_x, icon_color_y, 18)
        end

        local child_y = y0 + 4 * row_h
        local child_h = row_h * nested_icons
        local child_alpha = ease_out_cubic(
            clamp((nested_icons - 0.22) / 0.78, 0, 1))
        local child_click = ui_clicked and nested_icons > 0.96
        local saved_popup_alpha = MENU_RENDER_ALPHA

        if nested_icons > 0.015 then
            MENU_RENDER_ALPHA = saved_popup_alpha * child_alpha
            -- Extra indent distinguishes the nested settings from the basic ones.
            separator(child_y - 1)
            toggle_row(mx, my, child_click,
                row_x + 13, child_y, row_w - 13,
                "Fade by Distance", "world_fade_distance", false)
            separator(child_y + child_h - 1)

            slider_row(mx, my, child_click,
                lmb and nested_icons > 0.96,
                row_x + 13, child_y + child_h, row_w - 13,
                "Icon Size", "world_icon_size", 10, 48, "int")
            separator(child_y + 2 * child_h - 1)

            local glow_y = child_y + 2 * child_h
            local glow_swatch_s = 18
            local glow_swatch_x = row_x + row_w - glow_swatch_s - 12
            local glow_swatch_y = glow_y + 11
            local glow_color_hot = hover(mx, my,
                glow_swatch_x - 4, glow_swatch_y - 4, 26, 26)
            toggle_row(mx, my, child_click and not glow_color_hot,
                row_x + 13, glow_y, row_w - 13,
                "Icon Glow", "world_icon_glow_enabled", false)
            world_square_swatch(glow_swatch_x, glow_swatch_y,
                glow_swatch_s, world_color_from_prefix("world_icon_glow"))
            if child_click and glow_color_hot then
                fallen_open_color_at("world_icon_glow",
                    glow_swatch_x, glow_swatch_y, glow_swatch_s)
            end
        end
        MENU_RENDER_ALPHA = saved_popup_alpha

        -- Nested level 2: properties only appear when Icon Glow is enabled.
        local glow_base_y = child_y + 3 * child_h
        local glow_row_h = row_h * nested_glow
        local glow_alpha = ease_out_cubic(
            clamp((nested_glow - 0.22) / 0.78, 0, 1))
        local glow_click = child_click and nested_glow > 0.96
        if nested_glow > 0.015 then
            MENU_RENDER_ALPHA = saved_popup_alpha * glow_alpha
            separator(glow_base_y - 1)
            slider_row(mx, my, glow_click,
                lmb and nested_glow > 0.96,
                row_x + 24, glow_base_y, row_w - 24,
                "Glow Strength", "world_icon_glow_strength", 0, 100, "int")
            separator(glow_base_y + glow_row_h - 1)
            slider_row(mx, my, glow_click,
                lmb and nested_glow > 0.96,
                row_x + 24, glow_base_y + glow_row_h, row_w - 24,
                "Glow Spread", "world_icon_glow_spread", 1, 20, "int")
        end
        MENU_RENDER_ALPHA = saved_popup_alpha

        -- A hidden sub-slider must not keep consuming mouse movement.
        if not S.world_show_icons
            and A.active_slider == "world_icon_size"
        then
            A.active_slider = nil
        end
        if not S.world_icon_glow_enabled
            and (A.active_slider == "world_icon_glow_strength"
                or A.active_slider == "world_icon_glow_spread")
        then
            A.active_slider = nil
        end

    -- =========================================================
    -- NODE item settings.
    -- =========================================================
    elseif is_nodes then
        for i = 1, 3 do
            local item =
                WORLD_UI_ITEMS[i]

            local iy =
                py
                + 39
                + (i - 1) * 41

            if item
                and shell_h > (iy - py + 10)
            then
                resource_toggle_row(
                    mx,
                    my,
                    ui_clicked,
                    px + 8,
                    iy,
                    pw - 16,
                    item
                )

                if i < 3 then
                    line(
                        px + 20,
                        iy + 40,
                        px + pw - 20,
                        iy + 40,
                        C.divider,
                        1
                    )
                end
            end
        end

    -- =========================================================
    -- PLANT item settings.
    -- =========================================================
    elseif is_plants then
        for i = 4, 10 do
            local item =
                WORLD_UI_ITEMS[i]

            local row_index =
                i - 4

            local iy =
                py
                + 39
                + row_index * 41

            if item
                and shell_h > (iy - py + 10)
            then
                resource_toggle_row(
                    mx,
                    my,
                    ui_clicked,
                    px + 8,
                    iy,
                    pw - 16,
                    item
                )

                if i < 10 then
                    line(
                        px + 20,
                        iy + 40,
                        px + pw - 20,
                        iy + 40,
                        C.divider,
                        1
                    )
                end
            end
        end

    -- =========================================================
    -- DROPPED ITEMS settings.
    -- Common name/distance/icon/glow controls live in World ESP settings;
    -- this popup keeps only the category color to stay compact.
    -- =========================================================
    elseif is_drops then
        local row_x = px + 8
        local row_y = py + 39
        local row_w = pw - 16

        local color_prefix =
            "world_color_dropped_item"

        local swatch_s = 18
        local swatch_x =
            row_x + row_w - swatch_s - 12
        local swatch_y =
            row_y + 11

        local swatch_hot =
            hover(
                mx, my,
                swatch_x, swatch_y,
                swatch_s, swatch_s
            )

        text(
            row_x + 13,
            row_y + 14,
            "Dropped Color",
            FALLEN_HOVER_TEXT(
                "world_dropped_color",
                swatch_hot,
                C.text
            )
        )

        world_square_swatch(
            swatch_x,
            swatch_y,
            swatch_s,
            world_color_from_prefix(
                color_prefix
            )
        )

        if ui_clicked
            and swatch_hot
        then
            FALLEN_COLOR_INPUT_STOP(true)

            if A.world_color_picker_open
                and A.world_color_picker_key == color_prefix
            then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            else
                A.world_color_picker_key = color_prefix
                A.world_color_picker_open = true
                A.world_color_picker_drag = nil
                A.fov_picker_open = false
                A.fov_picker_drag = nil
            end

            A.world_color_picker_anchor_x =
                FALLEN_UI_X(swatch_x)
            A.world_color_picker_anchor_y =
                FALLEN_UI_Y(swatch_y)
            A.world_color_picker_anchor_w =
                FALLEN_UI_LEN(swatch_s)
            A.world_color_picker_anchor_h =
                FALLEN_UI_LEN(swatch_s)
        end

    -- =========================================================
    -- BODY BAG settings.
    -- Uses the same common name/distance/icon/glow controls as World ESP,
    -- with its own tint here.
    -- =========================================================
    elseif is_bodybag then
        local row_x = px + 8
        local row_y = py + 39
        local row_w = pw - 16

        local color_prefix =
            "world_color_body_bag"

        local swatch_s = 18
        local swatch_x =
            row_x + row_w - swatch_s - 12
        local swatch_y =
            row_y + 11

        local swatch_hot =
            hover(
                mx, my,
                swatch_x - 5, swatch_y - 5,
                swatch_s + 10, swatch_s + 10
            )

        text(
            row_x + 13,
            row_y + 14,
            "Body Bag Color",
            FALLEN_HOVER_TEXT(
                "world_body_bag_color",
                swatch_hot,
                C.text
            )
        )

        world_square_swatch(
            swatch_x,
            swatch_y,
            swatch_s,
            world_color_from_prefix(
                color_prefix
            )
        )

        if ui_clicked
            and swatch_hot
        then
            FALLEN_COLOR_INPUT_STOP(true)

            if A.world_color_picker_open
                and A.world_color_picker_key == color_prefix
            then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            else
                A.world_color_picker_key = color_prefix
                A.world_color_picker_open = true
                A.world_color_picker_drag = nil
                A.fov_picker_open = false
                A.fov_picker_drag = nil
            end

            A.world_color_picker_anchor_x =
                FALLEN_UI_X(swatch_x)
            A.world_color_picker_anchor_y =
                FALLEN_UI_Y(swatch_y)
            A.world_color_picker_anchor_w =
                FALLEN_UI_LEN(swatch_s)
            A.world_color_picker_anchor_h =
                FALLEN_UI_LEN(swatch_s)
        end

    -- =========================================================
    -- VISUAL GRENADE settings.
    -- One shared color controls both the flight trail and the timer outline.
    -- =========================================================
    elseif is_grenade then
        local row_x = px + 8
        local row_y = py + 39
        local row_w = pw - 16

        local color_prefix =
            "world_color_grenade"

        local swatch_s = 18
        local swatch_x =
            row_x + row_w - swatch_s - 12
        local swatch_y =
            row_y + 11

        local swatch_hot =
            hover(
                mx, my,
                swatch_x - 5, swatch_y - 5,
                swatch_s + 10, swatch_s + 10
            )

        text(
            row_x + 13,
            row_y + 14,
            "Trail / Ring Color",
            FALLEN_HOVER_TEXT(
                "world_grenade_color",
                swatch_hot,
                C.text
            )
        )

        world_square_swatch(
            swatch_x,
            swatch_y,
            swatch_s,
            world_color_from_prefix(
                color_prefix
            )
        )

        if ui_clicked
            and swatch_hot
        then
            FALLEN_COLOR_INPUT_STOP(true)

            if A.world_color_picker_open
                and A.world_color_picker_key == color_prefix
            then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            else
                A.world_color_picker_key = color_prefix
                A.world_color_picker_open = true
                A.world_color_picker_drag = nil
                A.fov_picker_open = false
                A.fov_picker_drag = nil
            end

            A.world_color_picker_anchor_x =
                FALLEN_UI_X(swatch_x)
            A.world_color_picker_anchor_y =
                FALLEN_UI_Y(swatch_y)
            A.world_color_picker_anchor_w =
                FALLEN_UI_LEN(swatch_s)
            A.world_color_picker_anchor_h =
                FALLEN_UI_LEN(swatch_s)
        end

    -- =========================================================
    -- BASE item settings.
    -- =========================================================
    elseif is_bases
        and type(WORLD_BASE_ITEMS) == "table"
        and type(world_base_compact_row) == "function"
    then
        local gap = 12

        local inner_w =
            pw - 16

        local col_w =
            math.floor(
                (inner_w - gap) * 0.5
            )

        local left_x =
            px + 8

        local right_x =
            left_x
            + col_w
            + gap

        for row = 1, 11 do
            local iy =
                py
                + 39
                + (row - 1) * 41

            local left_cfg =
                WORLD_BASE_ITEMS[row]

            local right_cfg =
                WORLD_BASE_ITEMS[
                    row + 11
                ]

            if left_cfg
                and shell_h > (iy - py + 10)
            then
                world_base_compact_row(
                    mx,
                    my,
                    ui_clicked,
                    left_x,
                    iy,
                    col_w,
                    left_cfg
                )
            end

            if right_cfg
                and shell_h > (iy - py + 10)
            then
                world_base_compact_row(
                    mx,
                    my,
                    ui_clicked,
                    right_x,
                    iy,
                    col_w,
                    right_cfg
                )
            end

            if row < 11 then
                line(
                    left_x + 12,
                    iy + 40,
                    left_x + col_w - 12,
                    iy + 40,
                    C.divider,
                    1
                )

                line(
                    right_x + 12,
                    iy + 40,
                    right_x + col_w - 12,
                    iy + 40,
                    C.divider,
                    1
                )
            end
        end
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            shell_h
        )

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    -- Remains open until LMB on the same three-dots control.

    MENU_RENDER_ALPHA =
        parent_alpha
end

local function draw_visuals_page(
    mx,
    my,
    clicked,
    lmb,
    rmb_clicked,
    cx,
    cy,
    cw
)
    A.base_box_settings_open = false
    A.base_box_settings_anim = 0
    A.base_box_settings_id = nil

    section_title(
        cx,
        cy,
        "World ESP"
    )

    card(
        cx,
        cy + 25,
        cw,
        7 * 41 + 8,
        11
    )

    local overlay_open =
        A.world_settings_open
        or (A.world_settings_anim or 0) > 0.02
        or A.world_color_picker_open == true
        or (A.world_color_picker_anim or 0) > 0.02

    local base_clicked =
        clicked
        and not overlay_open

    local global_y = cy + 29
    local node_y = global_y + 41
    local plant_y = node_y + 41
    local base_y = plant_y + 41
    local drops_y = base_y + 41
    local bodybag_y = drops_y + 41
    local grenade_y = bodybag_y + 41

    local global_dots_x = cx + cw - 79
    local global_dots_y = global_y + 8
    local node_dots_x = cx + cw - 79
    local node_dots_y = node_y + 8
    local plant_dots_x = cx + cw - 79
    local plant_dots_y = plant_y + 8
    local base_dots_x = cx + cw - 79
    local base_dots_y = base_y + 8
    local drops_dots_x = cx + cw - 79
    local drops_dots_y = drops_y + 8
    local bodybag_dots_x = cx + cw - 79
    local bodybag_dots_y = bodybag_y + 8
    local grenade_dots_x = cx + cw - 79
    local grenade_dots_y = grenade_y + 8

    local global_dots_hot = hover(mx, my, global_dots_x, global_dots_y, 27, 25)
    local node_dots_hot = hover(mx, my, node_dots_x, node_dots_y, 27, 25)
    local plant_dots_hot = hover(mx, my, plant_dots_x, plant_dots_y, 27, 25)
    local base_dots_hot = hover(mx, my, base_dots_x, base_dots_y, 27, 25)
    local drops_dots_hot = hover(mx, my, drops_dots_x, drops_dots_y, 27, 25)
    local bodybag_dots_hot = hover(mx, my, bodybag_dots_x, bodybag_dots_y, 27, 25)
    local grenade_dots_hot = hover(mx, my, grenade_dots_x, grenade_dots_y, 27, 25)

    -- GLOBAL MASTER.
    local old_global = S.world_esp_enabled == true
    toggle_row(mx, my, base_clicked and not global_dots_hot, cx, global_y, cw, "Enable World ESP", "world_esp_enabled", true)
    if old_global ~= (S.world_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, global_y + 40, cx + cw - 12, global_y + 40, C.divider, 1)

    -- NODE MASTER.
    local old_node = S.world_node_esp_enabled == true
    toggle_row(mx, my, base_clicked and not node_dots_hot, cx, node_y, cw, "Node ESP", "world_node_esp_enabled", true)
    if old_node ~= (S.world_node_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, node_y + 40, cx + cw - 12, node_y + 40, C.divider, 1)

    -- PLANT MASTER.
    local old_plant = S.world_plant_esp_enabled == true
    toggle_row(mx, my, base_clicked and not plant_dots_hot, cx, plant_y, cw, "Plant ESP", "world_plant_esp_enabled", true)
    if old_plant ~= (S.world_plant_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, plant_y + 40, cx + cw - 12, plant_y + 40, C.divider, 1)

    -- BASE MASTER.
    local old_base = S.world_base_esp_enabled == true
    toggle_row(mx, my, base_clicked and not base_dots_hot, cx, base_y, cw, "Base ESP", "world_base_esp_enabled", true)
    if old_base ~= (S.world_base_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, base_y + 40, cx + cw - 12, base_y + 40, C.divider, 1)

    -- DROPPED ITEMS MASTER.
    local old_drops = S.world_dropped_esp_enabled == true
    toggle_row(mx, my, base_clicked and not drops_dots_hot, cx, drops_y, cw, "Dropped Items", "world_dropped_esp_enabled", true)
    if old_drops ~= (S.world_dropped_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, drops_y + 40, cx + cw - 12, drops_y + 40, C.divider, 1)

    -- BODY BAG MASTER.
    local old_bodybag = S.world_body_bag_esp_enabled == true
    toggle_row(mx, my, base_clicked and not bodybag_dots_hot, cx, bodybag_y, cw, "Body Bag ESP", "world_body_bag_esp_enabled", true)
    if old_bodybag ~= (S.world_body_bag_esp_enabled == true) then
        _G.FALLEN_WORLD_FORCE_RESCAN = true
    end
    line(cx + 12, bodybag_y + 40, cx + cw - 12, bodybag_y + 40, C.divider, 1)

    -- VISUAL GRENADE.
    -- Independent from the World ESP master: watches Workspace/VFX directly.
    local old_grenade = S.world_grenade_esp_enabled == true
    toggle_row(
        mx,
        my,
        base_clicked and not grenade_dots_hot,
        cx,
        grenade_y,
        cw,
        "Visual Grenade",
        "world_grenade_esp_enabled",
        true
    )

    if old_grenade ~= (S.world_grenade_esp_enabled == true) then
        -- WORLD_ESP is declared later in the script, so communicate through
        -- globals here and let the runtime reset its private cache safely.
        _G.FALLEN_GRENADE_FORCE_RESCAN = true
        _G.FALLEN_GRENADE_RESET_TRACKS = true
    end

    -- Aimbot-style LMB ellipsis popups. Only one World popup at a time.
    if clicked and global_dots_hot then
        if A.world_settings_open and A.world_settings_group == "global" then
            A.world_settings_open = false
        else
            A.world_settings_group = "global"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and node_dots_hot then
        if A.world_settings_open and A.world_settings_group == "nodes" then
            A.world_settings_open = false
        else
            A.world_settings_group = "nodes"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and plant_dots_hot then
        if A.world_settings_open and A.world_settings_group == "plants" then
            A.world_settings_open = false
        else
            A.world_settings_group = "plants"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and base_dots_hot then
        if A.world_settings_open and A.world_settings_group == "bases" then
            A.world_settings_open = false
        else
            A.world_settings_group = "bases"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and drops_dots_hot then
        if A.world_settings_open and A.world_settings_group == "drops" then
            A.world_settings_open = false
        else
            A.world_settings_group = "drops"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and bodybag_dots_hot then
        if A.world_settings_open and A.world_settings_group == "bodybag" then
            A.world_settings_open = false
        else
            A.world_settings_group = "bodybag"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end

    elseif clicked and grenade_dots_hot then
        if A.world_settings_open and A.world_settings_group == "grenade" then
            A.world_settings_open = false
        else
            A.world_settings_group = "grenade"
            A.world_settings_open = true
        end
        A.world_color_picker_open = false
        A.world_color_picker_drag = nil
        A.fov_picker_open = false
        A.fov_picker_drag = nil
        FALLEN_COLOR_INPUT_STOP(true)
        if numeric_stop then numeric_stop(true) end
    end

    local popup_dots_x = global_dots_x
    local popup_dots_y = global_dots_y

    if A.world_settings_group == "nodes" then
        popup_dots_x = node_dots_x
        popup_dots_y = node_dots_y
    elseif A.world_settings_group == "plants" then
        popup_dots_x = plant_dots_x
        popup_dots_y = plant_dots_y
    elseif A.world_settings_group == "bases" then
        popup_dots_x = base_dots_x
        popup_dots_y = base_dots_y
    elseif A.world_settings_group == "drops" then
        popup_dots_x = drops_dots_x
        popup_dots_y = drops_dots_y
    elseif A.world_settings_group == "bodybag" then
        popup_dots_x = bodybag_dots_x
        popup_dots_y = bodybag_dots_y
    elseif A.world_settings_group == "grenade" then
        popup_dots_x = grenade_dots_x
        popup_dots_y = grenade_dots_y
    end

    draw_world_settings_popup(
        mx,
        my,
        clicked,
        lmb,
        popup_dots_x,
        popup_dots_y
    )
end

-- =========================================================
-- Aimbot runtime
-- Ported from the user's supplied custom-API script.
-- UIManager reads were replaced with our own S state.
-- =========================================================

local FAP = {
    bullet_speed = 1000.0,
    gravity = 35.0,
    weapon = nil,
    locked_target_addr = nil,

    current_target_addr = nil,
    current_target_name = nil,
    current_target_pos = nil,
    current_target_health = nil,

    -- Snapshot of the exact Auto Prediction parameters used for this target.
    current_prediction_time = 0,
    current_prediction_gravity = 0,
    current_prediction_speed = 0,
    current_auto_prediction = false,

    current_target_seen = 0,

    last_weapon_scan = 0,
    last_weapon_name = nil,
}

local FAP_WEAPON_STATS = {
    ["Bruno's M4A1"] = { speed = 1000, gravity = 18 },
    ["Military Barret"] = { speed = 1500, gravity = 25 },
    ["Military Barrett"] = { speed = 1500, gravity = 25 },
    ["Military M4A1"] = { speed = 950, gravity = 18 },
    ["Military M39"] = { speed = 900, gravity = 18 },
    ["Military MP7"] = { speed = 750, gravity = 15 },
    ["Military PKM"] = { speed = 850, gravity = 18 },
    ["Military USP"] = { speed = 650, gravity = 12 },
    ["Military AA12"] = { speed = 700, gravity = 15 },

    ["Salvaged AK47"] = { speed = 800, gravity = 15 },
    ["Salvaged AK4"] = { speed = 800, gravity = 15 },
    ["Salvaged AK74u"] = { speed = 750, gravity = 15 },
    ["Salvaged Sniper"] = { speed = 1100, gravity = 20 },
    ["Salvaged M14"] = { speed = 850, gravity = 18 },
    ["Salvaged SMG"] = { speed = 700, gravity = 12 },
    ["Salvaged Skorpion"] = { speed = 650, gravity = 12 },
    ["Salvaged Python"] = { speed = 750, gravity = 15 },
    ["Salvaged P250"] = { speed = 650, gravity = 12 },
    ["Salvaged Pipe Rifle"] = { speed = 800, gravity = 20 },
    ["Salvaged Pump Action"] = { speed = 550, gravity = 15 },
    ["Salvaged Shotgun"] = { speed = 550, gravity = 15 },
    ["Salvaged Double Barrel"] = { speed = 550, gravity = 15 },
    ["Salvaged Break Action"] = { speed = 550, gravity = 15 },

    ["Crossbow"] = { speed = 400, gravity = 35 },
    ["Wooden Bow"] = { speed = 300, gravity = 30 },
    ["Nail Gun"] = { speed = 350, gravity = 20 },
    ["Nailgun"] = { speed = 350, gravity = 20 },

    ["Wooden Spear"] = { speed = 200, gravity = 45 },
    ["Stone Spear"] = { speed = 200, gravity = 45 },
    ["Pumpkin Launcher"] = { speed = 300, gravity = 50 },
    ["Salvaged RPG"] = { speed = 400, gravity = 60 },
}

local FAP_BODY_NAMES = {
    Head = true,
    UpperTorso = true,
    LowerTorso = true,
    LeftHand = true,
    RightHand = true,
    LeftUpperArm = true,
    RightUpperArm = true,
    LeftLowerArm = true,
    RightLowerArm = true,
    LeftUpperLeg = true,
    RightUpperLeg = true,
    LeftLowerLeg = true,
    RightLowerLeg = true,
    LeftFoot = true,
    RightFoot = true,
    Humanoid = true,
    HumanoidRootPart = true,
    Hair = true,
    Face = true,
    BodyColors = true,
}

local function fap_name(obj)
    if not obj then return nil end

    local n = nil

    pcall(function()
        n = obj:get_name()
    end)

    if n and n ~= "" then
        return n
    end

    pcall(function()
        n = obj.Name
    end)

    if n and n ~= "" then
        return n
    end

    return nil
end

local function fap_class(obj)
    if not obj then return nil end

    local c = nil

    pcall(function()
        c = obj:get_class()
    end)

    if c and c ~= "" then
        return c
    end

    pcall(function()
        c = obj.ClassName
    end)

    return c
end

local function fap_find_stats(name)
    if not name then
        return nil, nil
    end

    if FAP_WEAPON_STATS[name] then
        return FAP_WEAPON_STATS[name], name
    end

    local lname = string.lower(tostring(name))

    for k, v in pairs(FAP_WEAPON_STATS) do
        local lk = string.lower(k)

        if string.find(lname, lk, 1, true)
            or string.find(lk, lname, 1, true)
        then
            return v, k
        end
    end

    return nil, nil
end

local function fap_possible_weapon(name, class)
    if not name or name == "" then
        return false
    end

    if FAP_BODY_NAMES[name] then
        return false
    end

    if class ~= "Model" and class ~= "Tool" then
        return false
    end

    if fap_find_stats(name) then
        return true
    end

    local lname = string.lower(tostring(name))

    local keys = {
        "ak", "m4", "m39", "aa12", "mp7", "pkm", "usp",
        "barret", "barrett", "shotgun", "smg", "p250",
        "python", "rpg", "sniper", "bow", "spear", "nail",
        "crossbow", "skorpion", "rifle", "launcher",
    }

    for _, key in ipairs(keys) do
        if string.find(lname, key, 1, true) then
            return true
        end
    end

    return false
end

local function fap_detect_weapon()
    local tool = nil

    pcall(function()
        if rbx and rbx.local_tool then
            tool = rbx.local_tool()
        end
    end)

    if tool then
        local n = fap_name(tool)
        local c = fap_class(tool)

        if fap_find_stats(n)
            or fap_possible_weapon(n, c)
        then
            return n
        end
    end

    local char = nil

    pcall(function()
        if rbx and rbx.local_character then
            char = rbx.local_character()
        end
    end)

    if not char then
        return nil
    end

    local children = nil

    pcall(function()
        children = char:get_children()
    end)

    if type(children) ~= "table" then
        return nil
    end

    for _, child in ipairs(children) do
        local n = fap_name(child)
        local c = fap_class(child)

        if fap_possible_weapon(n, c) then
            return n
        end
    end

    return nil
end

local function fap_refresh_weapon()
    if S.aim_auto_prediction ~= true then
        FAP.bullet_speed = 1000.0
        FAP.gravity = 35.0
        FAP.weapon = nil
        return
    end

    local now = tick()

    -- Avoid rescanning the local character every frame.
    if now - (FAP.last_weapon_scan or 0) < 0.25 then
        return
    end

    FAP.last_weapon_scan = now

    local weapon = fap_detect_weapon()
    FAP.weapon = weapon

    local stats = fap_find_stats(weapon)

    if stats then
        FAP.bullet_speed =
            tonumber(stats.speed)
            or 1000.0

        FAP.gravity =
            tonumber(stats.gravity)
            or 35.0
    else
        FAP.bullet_speed = 1000.0
        FAP.gravity = 35.0
    end

    -- Same explicit aliases/special cases used by the pasted script.
    if weapon == "Wooden Bow"
        or weapon == "Bow"
    then
        FAP.bullet_speed = 300
        FAP.gravity = 30

    elseif weapon == "Crossbow" then
        FAP.bullet_speed = 400
        FAP.gravity = 35

    elseif weapon == "Nail Gun"
        or weapon == "Nailgun"
    then
        FAP.bullet_speed = 350
        FAP.gravity = 20

    elseif weapon == "Military Barret"
        or weapon == "Military Barrett"
        or weapon == "Barret"
        or weapon == "Barrett"
    then
        FAP.bullet_speed = 1500
        FAP.gravity = 25

    elseif weapon == "Military M4A1"
        or weapon == "M4"
        or weapon == "M4A1"
    then
        FAP.bullet_speed = 950
        FAP.gravity = 18

    elseif weapon == "Bruno's M4A1"
        or weapon == "Brunos M4A1"
        or weapon == "Bruno M4A1"
    then
        FAP.bullet_speed = 1000
        FAP.gravity = 18

    elseif weapon == "Salvaged AK47"
        or weapon == "AK47"
        or weapon == "Salvaged AK4"
        or weapon == "AK4"
    then
        FAP.bullet_speed = 800
        FAP.gravity = 15

    elseif weapon == "Salvaged AK74u"
        or weapon == "AK74u"
        or weapon == "AK74U"
    then
        FAP.bullet_speed = 750
        FAP.gravity = 15

    elseif weapon == "Salvaged RPG"
        or weapon == "RPG"
    then
        FAP.bullet_speed = 400
        FAP.gravity = 60

    elseif weapon == "Pumpkin Launcher" then
        FAP.bullet_speed = 300
        FAP.gravity = 50
    end
end

local function fap_vec3_valid(v)
    return
        v
        and v.X ~= nil
        and v.Y ~= nil
        and v.Z ~= nil
end

local function fap_read_velocity_addr(addr)
    local out = nil

    pcall(function()
        if addr and addr ~= 0 then
            local valid =
                not (memory and memory.is_valid)
                or memory.is_valid(addr)

            if not valid then
                return
            end

            local inst =
                rbx
                and rbx.instance
                and rbx.instance(addr)
                or nil

            if inst and type(inst.get_velocity) == "function" then
                local v = inst:get_velocity()
                if fap_vec3_valid(v) then
                    out = v
                    return
                end
            end

            if memory
                and memory.read_ptr
                and memory.read_vec3
                and memory.offsets
            then
                local iaddr =
                    (inst and inst.addr)
                    or addr

                if memory.is_valid and not memory.is_valid(iaddr) then
                    return
                end

                local prim =
                    memory.read_ptr(
                        iaddr
                        + memory.offsets.Primitive
                    )

                if prim
                    and prim ~= 0
                    and (not memory.is_valid or memory.is_valid(prim))
                then
                    out =
                        memory.read_vec3(
                            prim
                            + memory.offsets.AssemblyLinearVelocity
                        )
                end
            end
        end
    end)

    if fap_vec3_valid(out) then
        return {
            X = out.X,
            Y = out.Y,
            Z = out.Z,
        }
    end

    return nil
end

local function fap_target_velocity(p)
    local vel = nil

    if p
        and p.hrp_addr
        and p.hrp_addr ~= 0
    then
        vel =
            fap_read_velocity_addr(
                p.hrp_addr
            )

        if fap_vec3_valid(vel) then
            return vel
        end

        pcall(function()
            local hrp =
                rbx.instance(
                    p.hrp_addr
                )

            if hrp
                and hrp.get_velocity
            then
                vel =
                    hrp:get_velocity()
            end
        end)

        if fap_vec3_valid(vel) then
            return {
                X = vel.X,
                Y = vel.Y,
                Z = vel.Z,
            }
        end
    end

    if p
        and p.head_addr
        and p.head_addr ~= 0
    then
        vel =
            fap_read_velocity_addr(
                p.head_addr
            )

        if fap_vec3_valid(vel) then
            return vel
        end

        pcall(function()
            local head =
                rbx.instance(
                    p.head_addr
                )

            if head
                and head.get_velocity
            then
                vel =
                    head:get_velocity()
            end
        end)

        if fap_vec3_valid(vel) then
            return {
                X = vel.X,
                Y = vel.Y,
                Z = vel.Z,
            }
        end
    end

    return {
        X = 0,
        Y = 0,
        Z = 0,
    }
end

local function fap_predict(p, pos, cam)
    if not pos then
        return nil
    end

    if S.aim_auto_prediction ~= true then
        return {
            X = pos.X,
            Y = pos.Y,
            Z = pos.Z,
        }
    end

    local px = pos.X
    local py = pos.Y
    local pz = pos.Z

    local bullet_speed =
        tonumber(FAP.bullet_speed)
        or 1000

    local gravity =
        tonumber(FAP.gravity)
        or 35

    if bullet_speed < 1 then
        bullet_speed = 1000
    end

    local dist = 0
    local horizontal_dist = 0

    if cam
        and cam.X ~= nil
        and cam.Y ~= nil
        and cam.Z ~= nil
    then
        local dx = px - cam.X
        local dy = py - cam.Y
        local dz = pz - cam.Z

        local horizontal_sq =
            dx * dx
            + dz * dz

        horizontal_dist =
            math.sqrt(
                horizontal_sq
            )

        dist =
            math.sqrt(
                horizontal_sq
                + dy * dy
            )
    elseif p then
        dist =
            tonumber(p.distance)
            or 0

        horizontal_dist = dist
    end

    -- Full 3D travel time stays in use for movement lead.
    local time_to_hit =
        clamp(
            dist / bullet_speed,
            0,
            3
        )

    local vel =
        fap_target_velocity(p)

    local vx = vel.X or 0
    local vy = vel.Y or 0
    local vz = vel.Z or 0

    local hspeed =
        math.sqrt(
            vx * vx
            + vz * vz
        )

    local pred_scale = 1.0

    local weapon_name =
        string.lower(
            tostring(
                FAP.weapon
                or ""
            )
        )

    local is_bow =
        string.find(
            weapon_name,
            "bow",
            1,
            true
        ) ~= nil
        or string.find(
            weapon_name,
            "crossbow",
            1,
            true
        ) ~= nil

    if is_bow then
        if hspeed > 95 then
            pred_scale = 0.85
        elseif hspeed > 34 then
            pred_scale = 0.95
        else
            pred_scale = 1.00
        end
    else
        if hspeed > 34 then
            pred_scale = 0.14
        elseif hspeed > 24 then
            pred_scale = 0.20
        elseif hspeed > 16 then
            pred_scale = 0.32
        elseif hspeed > 8 then
            pred_scale = 0.48
        else
            pred_scale = 0.62
        end
    end

    local max_hspeed =
        is_bow
        and 130
        or 95

    if hspeed > max_hspeed
        and hspeed > 0
    then
        local mul =
            max_hspeed
            / hspeed

        vx = vx * mul
        vz = vz * mul
    end

    local y_scale =
        is_bow
        and 0.20
        or 0.04

    if math.abs(vy) < 3 then
        y_scale = 0
    end

    local aim_x =
        px
        + vx
        * time_to_hit
        * pred_scale

    local aim_y =
        py
        + vy
        * time_to_hit
        * y_scale

    local aim_z =
        pz
        + vz
        * time_to_hit
        * pred_scale

    -- Height-aware gravity:
    -- flat ground stays the same, but large elevation differences no longer
    -- inflate the vertical compensation just because the 3D distance is longer.
    local gravity_time =
        clamp(
            horizontal_dist
            / bullet_speed,
            0,
            3
        )

    local drop =
        0.5
        * gravity
        * gravity_time
        * gravity_time

    aim_y =
        aim_y
        + drop

    return {
        X = aim_x,
        Y = aim_y,
        Z = aim_z,
        time = time_to_hit,
    }
end

local function fap_find_bone_pos(p, names)
    if not p
        or type(p.bones) ~= "table"
    then
        return nil
    end

    local wanted = {}

    for _, name in ipairs(names) do
        wanted[string.lower(name)] = true
    end

    for _, bone in ipairs(p.bones) do
        local name =
            bone
            and (
                bone.name
                or bone.Name
            )

        local pos =
            bone
            and (
                bone.position
                or bone.Position
                or bone.pos
            )

        if name
            and pos
            and pos.X ~= nil
            and pos.Y ~= nil
            and pos.Z ~= nil
            and wanted[string.lower(tostring(name))]
        then
            return {
                X = pos.X,
                Y = pos.Y,
                Z = pos.Z,
            }
        end
    end

    return nil
end

local function fap_target_pos(p)
    if not p then
        return nil
    end

    local part =
        tostring(
            S.aim_target_part
            or "Head"
        )

    if part == "Head" then
        if p.head_pos
            and p.head_pos.X
            and p.head_pos.Y
            and p.head_pos.Z
        then
            return p.head_pos
        end

        local head =
            fap_find_bone_pos(
                p,
                { "Head" }
            )

        if head then
            return head
        end
    end

    if part == "UpperTorso" then
        local upper =
            fap_find_bone_pos(
                p,
                {
                    "UpperTorso",
                    "Torso",
                }
            )

        if upper then
            return upper
        end
    end

    if part == "LowerTorso" then
        local lower =
            fap_find_bone_pos(
                p,
                {
                    "LowerTorso",
                    "Torso",
                }
            )

        if lower then
            return lower
        end
    end

    if part == "Torso" then
        local torso =
            fap_find_bone_pos(
                p,
                {
                    "UpperTorso",
                    "Torso",
                    "LowerTorso",
                }
            )

        if torso then
            return torso
        end
    end

    if part == "HumanoidRootPart" then
        local root =
            fap_find_bone_pos(
                p,
                {
                    "HumanoidRootPart",
                    "RootPart",
                }
            )

        if root then
            return root
        end

        if p.position
            and p.position.X
            and p.position.Y
            and p.position.Z
        then
            return {
                X = p.position.X,
                Y = p.position.Y,
                Z = p.position.Z,
            }
        end
    end

    -- Cache-position fallbacks for rigs where bone data is unavailable.
    if p.position
        and p.position.X
        and p.position.Y
        and p.position.Z
    then
        local add_y = 2.0

        if part == "Torso"
            or part == "UpperTorso"
        then
            add_y = 1.45
        elseif part == "LowerTorso" then
            add_y = 0.75
        elseif part == "HumanoidRootPart" then
            add_y = 0
        end

        return {
            X = p.position.X,
            Y = p.position.Y + add_y,
            Z = p.position.Z,
        }
    end

    return nil
end

local function fap_valid_target(p)
    if not p
        or p.is_self
        or p.is_knocked
        or p.is_dead
    then
        return false
    end

    if p.health ~= nil
        and (
            tonumber(p.health)
            or 0
        ) <= 0
    then
        return false
    end

    if p.address ~= nil
        and p.address == 0
    then
        return false
    end

    local pos =
        fap_target_pos(p)

    if not pos then
        return false
    end

    if pos.X == 0
        and pos.Y == 0
        and pos.Z == 0
    then
        return false
    end

    local max_dist =
        tonumber(S.aim_max_dist)
        or 1200

    if p.distance
        and (
            p.distance <= 1
            or p.distance > max_dist
        )
    then
        return false
    end

    return true
end

local function fap_hold_down()
    return FALLEN_BIND_ACTIVE("aim")
end

local function fap_clear_lock()
    FAP.locked_target_addr = nil

    FAP.current_target_addr = nil
    FAP.current_target_name = nil
    FAP.current_target_pos = nil
    FAP.current_target_health = nil
    FAP.current_prediction_time = 0
    FAP.current_prediction_gravity = 0
    FAP.current_prediction_speed = 0
    FAP.current_auto_prediction = false
    FAP.current_target_seen = 0
end

local function fap_find_target(cross, cam)
    if not players
        or type(players.get_all) ~= "function"
    then
        return nil
    end

    local ok, all =
        pcall(
            players.get_all
        )

    if not ok
        or type(all) ~= "table"
    then
        return nil
    end

    local fov =
        clamp(
            tonumber(S.aim_fov_size)
            or 50,
            10,
            600
        )

    local use_fov =
        S.aim_fov_enabled == true

    local best = nil
    local best_sd = math.huge

    -- Sticky Aim: keep the same valid target while the aim key is held.
    if S.sticky_aim == true
        and FAP.locked_target_addr
    then
        for _, p in ipairs(all) do
            if p.address
                == FAP.locked_target_addr
            then
                if fap_valid_target(p) then
                    return p
                end

                FAP.locked_target_addr = nil
                break
            end
        end
    end

    for _, p in ipairs(all) do
        if fap_valid_target(p) then
            local pos =
                fap_target_pos(p)

            local predicted =
                fap_predict(
                    p,
                    pos,
                    cam
                )
                or pos

            local s = nil

            pcall(function()
                s =
                    aim.world_to_screen(
                        predicted
                    )
            end)

            if s
                and s.visible
            then
                local dx =
                    (s.X or 0)
                    - (cross.X or 0)

                local dy =
                    (s.Y or 0)
                    - (cross.Y or 0)

                local sd =
                    math.sqrt(
                        dx * dx
                        + dy * dy
                    )

                if (
                        not use_fov
                        or sd <= fov
                    )
                    and sd < best_sd
                then
                    best_sd = sd
                    best = p
                end
            end
        end
    end

    if best
        and S.sticky_aim == true
    then
        FAP.locked_target_addr =
            best.address
    end

    return best
end



-- =========================================================
-- Held firearm check (keeps RCS & shot trackers off on hands/melee/menu)
-- =========================================================
FALLEN_BLOCKED_NON_GUN_KW = {
    "spear", "rock", "stone", "torch", "axe", "pickaxe", "hatchet",
    "shovel", "drill", "chainsaw", "machete", "knife", "sword",
    "hammer", "blueprint", "plan", "medkit", "bandage", "syringe",
    "wire cutters", "dynamite", "charge", "boulder", "lighter",
    "keycard", "card", "flashlight", "flare", "binocular", "map",
    "compass", "wrench", "crowbar", "bottle", "food", "water", "bag",
}

FALLEN_FIREARM_KW = {
    "ak", "m4", "m39", "aa12", "mp7", "pkm", "usp", "barret", "barrett",
    "shotgun", "smg", "p250", "python", "rpg", "sniper", "bow",
    "crossbow", "skorpion", "rifle", "launcher", "nail", "m14",
    "revolver", "pistol", "glock", "deagle", "scar", "famas",
    "thompson", "vector", "aug", "dmr", "carbine", "pipe", "break action",
    "double barrel", "pump action",
}

function FALLEN_IS_BLOCKED_NON_GUN(name)
    if not name or name == "" then
        return false
    end
    local low = string.lower(tostring(name))
    local blocked = FALLEN_BLOCKED_NON_GUN_KW
    for i = 1, #blocked do
        if string.find(low, blocked[i], 1, true) then
            return true
        end
    end
    return false
end

function FALLEN_IS_FIREARM_NAME(name)
    if not name or name == "" then
        return false
    end
    local low = string.lower(tostring(name))

    local firearms = FALLEN_FIREARM_KW
    for i = 1, #firearms do
        if string.find(low, firearms[i], 1, true) then
            return true
        end
    end

    return false
end

function FALLEN_CHECK_VMS_HAS_GUN_SAFE()
    local ws = rbx.workspace()
    local vfx = ws and ws:find_first_child("VFX")
    local vms = vfx and vfx:find_first_child("VMS")
    if not vms then
        return false
    end
    local children = vms:get_children()
    if type(children) ~= "table" then
        return false
    end
    local limit = #children
    if limit > 10 then limit = 10 end
    for i = 1, limit do
        local c = children[i]
        local n = c and c.get_name and c:get_name()
        if n and (FALLEN_IS_FIREARM_NAME(n) or (fap_find_stats and fap_find_stats(n) and not FALLEN_IS_BLOCKED_NON_GUN(n))) then
            return true
        end
    end
    return false
end

function FALLEN_LOCAL_HOLDING_GUN()
    local now = tick()
    local lmb_now = (S.visible ~= true) and (type(key_down) == "function" and key_down(VK_LBUTTON) == true)
    local shot_edge = lmb_now and A.local_gun_prev_lmb ~= true
    A.local_gun_prev_lmb = lmb_now

    local cache = A.local_gun_cache
    if not shot_edge
        and type(cache) == "table"
        and now - (tonumber(cache.t) or 0) < 0.18
    then
        return cache.val == true
    end

    local holding = false
    local blocked_non_gun = false
    local tool_str = nil
    local lp_has_gun = false

    if players and type(players.get_local) == "function" then
        local ok, lp = pcall(players.get_local)
        if ok and type(lp) == "table" then
            if type(lp.tool) == "string" and lp.tool ~= "" then
                tool_str = lp.tool
            end
            lp_has_gun = lp.has_gun == true
            if tool_str then
                if FALLEN_IS_FIREARM_NAME(tool_str) then
                    holding = true
                elseif FALLEN_IS_BLOCKED_NON_GUN(tool_str) then
                    blocked_non_gun = true
                end
            end
        end
    end

    if not holding and not blocked_non_gun and rbx and type(rbx.local_tool) == "function" then
        local ok, t = pcall(rbx.local_tool)
        if ok and t then
            local n = fap_name and fap_name(t) or nil
            if n and n ~= "" then
                tool_str = n
                if FALLEN_IS_FIREARM_NAME(n) then
                    holding = true
                elseif fap_find_stats and fap_find_stats(n) and not FALLEN_IS_BLOCKED_NON_GUN(n) then
                    holding = true
                elseif FALLEN_IS_BLOCKED_NON_GUN(n) then
                    blocked_non_gun = true
                end
            end
        end
    end

    if not holding and not blocked_non_gun and lp_has_gun then
        holding = true
    end

    if not holding and not blocked_non_gun and type(fap_detect_weapon) == "function" then
        if shot_edge or (now - (tonumber(A.local_detect_weapon_t) or 0)) >= 0.45 then
            A.local_detect_weapon_t = now
            local ok, w = pcall(fap_detect_weapon)
            A.local_detect_weapon_val = (ok and w and w ~= "") and w or false
        end
        local dw = A.local_detect_weapon_val
        if dw then
            if FALLEN_IS_FIREARM_NAME(dw) then
                holding = true
            elseif fap_find_stats and fap_find_stats(dw) and not FALLEN_IS_BLOCKED_NON_GUN(dw) then
                holding = true
            elseif FALLEN_IS_BLOCKED_NON_GUN(dw) then
                blocked_non_gun = true
            end
        end
    elseif holding or blocked_non_gun then
        A.local_detect_weapon_t = now
        A.local_detect_weapon_val = false
    end

    if not holding and not blocked_non_gun and rbx and type(rbx.workspace) == "function" then
        if shot_edge or now - (tonumber(A.local_vms_check_t) or 0) >= 0.50 then
            A.local_vms_check_t = now
            local ok, vms_gun = pcall(FALLEN_CHECK_VMS_HAS_GUN_SAFE)
            A.local_vms_has_gun = (ok and vms_gun == true)
        end
        if A.local_vms_has_gun == true then
            holding = true
        end
    end

    if type(cache) ~= "table" then
        cache = {}
        A.local_gun_cache = cache
    end
    cache.t = now
    cache.val = holding
    return holding
end

FALLEN_BT_SCRATCH_V0 = FALLEN_BT_SCRATCH_V0 or { X = 0, Y = 0, Z = 0 }
FALLEN_BT_SCRATCH_V1 = FALLEN_BT_SCRATCH_V1 or { X = 0, Y = 0, Z = 0 }

function FALLEN_MAKE_VEC3(x, y, z)
    if type(Vector3) == "function" or type(Vector3) == "table" then
        local ok, v = pcall(Vector3, x, y, z)
        if ok and v then return v end
    end
    if type(Vector3) == "table" then
        local ctor = Vector3.new or Vector3.New
        if type(ctor) == "function" then
            local ok, v = pcall(ctor, x, y, z)
            if ok and v then return v end
        end
    end
    return { X = x, Y = y, Z = z, x = x, y = y, z = z, [1] = x, [2] = y, [3] = z }
end

-- =========================================================
-- Recoil Control (ported from the supplied Infernal.lua algorithm)
-- Cursor/camera separation, sensitivity learning, axis guards and smooth debt.
-- Prefer Infernal's camera API when present; fall back to documented Blueberry aim API.
-- =========================================================
local FALLEN_RCS_VERSION =
    (tonumber(_G.FALLEN_RCS_VERSION) or 0) + 1
_G.FALLEN_RCS_VERSION = FALLEN_RCS_VERSION
_G.FALLEN_RCS_STATUS = "initializing"
_G.FALLEN_RCS_LAST_ERROR = nil

local FALLEN_RCS = (function()
    local M = {}
    local LMB = 0x01
    local AFTER_FIRE_MS = 150
    local MAX_RECOIL_DEG = 20
    local CURSOR_JUMP_PX = 200
    local EDGE_PX = 2
    local USER_PX_X, USER_PX_Y = 2, 6
    local SMOOTH = 0.70
    local CAL_WINDOW_MS, CAL_MIN_PX = 120, 15

    local st = {
        prev_p = nil, prev_y = nil,
        mx = nil, my = nil, ux = 0, uy = 0,
        blind_x = false, blind_y = false,
        sens_x = 0.10, sens_y = -0.08,
        cal_t = 0, cal_px = 0, cal_py = 0,
        cal_dx = 0, cal_dy = 0, cal_dirty = false,
        debt_p = 0, debt_y = 0,
        fire_end = 0, shooting = false,
        last_roll = 0, human_roll = 0.2,
        status = "waiting for enable",
    }
    local pending_p, pending_y = 0, 0

    local function bound(x, a, b)
        return math.max(a, math.min(b, x))
    end
    local function wrap(x)
        while x > 180 do x = x - 360 end
        while x < -180 do x = x + 360 end
        return x
    end
    local function atan2(y, x)
        if type(math.atan2) == "function" then
            return math.atan2(y, x)
        end
        if x > 0 then return math.atan(y / x) end
        if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
        if y > 0 then return math.pi * 0.5 end
        if y < 0 then return -math.pi * 0.5 end
        return 0
    end
    local function now_ms()
        local fn = utility and (utility.get_tick_count or utility.GetTickCount)
        if type(fn) == "function" then
            local ok, value = pcall(fn)
            if ok and tonumber(value) then return tonumber(value) end
        end
        if type(tick) == "function" then
            local ok, value = pcall(tick)
            if ok and tonumber(value) then return tonumber(value) * 1000 end
        end
        return os.clock() * 1000
    end
    local function is_down_value(value)
        return value == true or (type(value) == "number" and value ~= 0)
    end
    -- Do not return early on a successful false result from one input API:
    -- Blueberry builds expose different subsets of these functions.
    local function key_down(vk)
        if input then
            local fn = input.is_mouse_down or input.IsMouseDown
            if type(fn) == "function" then
                local ok, value = pcall(fn, vk)
                if ok and is_down_value(value) then return true end
            end
            fn = input.is_key_down or input.IsKeyDown
            if type(fn) == "function" then
                local ok, value = pcall(fn, vk)
                if ok and is_down_value(value) then return true end
            end
        end
        if Windows and type(Windows.IsKeyPressed) == "function" then
            local ok, value = pcall(Windows.IsKeyPressed, vk)
            if ok and is_down_value(value) then return true end
        end
        if utility then
            local fn = utility.key_down or utility.KeyDown
            if type(fn) == "function" then
                local ok, value = pcall(fn, vk)
                if ok and is_down_value(value) then return true end
            end
        end
        return false
    end
    local function read_xy(a, b)
        if type(a) == "table" then
            local t = a
            a = t.X or t.x or t.Width or t.width or t[1]
            b = t.Y or t.y or t.Height or t.height or t[2]
        end
        a, b = tonumber(a), tonumber(b)
        if a and b then return a, b end
        return nil
    end
    local function read_cursor()
        -- Match the source script's priority: input cursor first, utility fallback second.
        if input then
            local fn = input.GetMousePosition or input.get_mouse_position or input.get_mouse_pos
            if type(fn) == "function" then
                local ok, a, b = pcall(fn)
                if ok then
                    local x, y = read_xy(a, b)
                    if x then return x, y end
                end
            end
        end
        if utility then
            local fn = utility.GetMousePos or utility.get_mouse_pos
            if type(fn) == "function" then
                local ok, a, b = pcall(fn)
                if ok then
                    local x, y = read_xy(a, b)
                    if x then return x, y end
                end
            end
        end
        if Windows and type(Windows.GetMousePos) == "function" then
            local ok, a, b = pcall(Windows.GetMousePos)
            if ok then
                local x, y = read_xy(a, b)
                if x then return x, y end
            end
        end
        return nil
    end
    local function screen_size()
        if type(ScreenSize) == "function" then
            local ok, dim = pcall(ScreenSize)
            if ok and type(dim) == "table" then
                local w = tonumber(dim.Width or dim.width or dim.X or dim.x)
                local h = tonumber(dim.Height or dim.height or dim.Y or dim.y)
                if w and h then return w, h end
            end
        end
        if rbx and type(rbx.screen_dim) == "function" then
            local ok, dim = pcall(rbx.screen_dim)
            if ok and type(dim) == "table" then
                local w = tonumber(dim.Width or dim.width or dim.X or dim.x)
                local h = tonumber(dim.Height or dim.height or dim.Y or dim.y)
                if w and h then return w, h end
            end
        end
        local fn = (draw and (draw.GetScreenSize or draw.get_screen_size))
            or (utility and (utility.GetScreenSize or utility.get_screen_size))
        if type(fn) == "function" then
            local ok, a, b = pcall(fn)
            if ok then
                local w, h = read_xy(a, b)
                if w and h then return w, h end
            end
        end
        return nil
    end
    local function get_angles_from_matrix(mat)
        if not mat then return nil end
        local ok, m3, m6, m9 = pcall(function()
            return tonumber(mat[3]), tonumber(mat[6]), tonumber(mat[9])
        end)
        if not ok or not m3 or not m6 or not m9 then return nil end
        local fx, fy, fz = -m3, -m6, -m9
        local len = math.sqrt(fx * fx + fy * fy + fz * fz)
        if len < 0.001 then return nil end
        local pitch = math.deg(math.asin(bound(fy / len, -1, 1)))
        local yaw = math.deg(atan2(fx, -fz))
        return pitch, yaw
    end
    -- Prefer the same camera.get_look_vector() used by Infernal.lua.
    -- The documented aim matrix is a fallback for builds without that wrapper.
    function M.angles()
        if camera then
            local fn = camera.get_look_vector or camera.GetLookVector
            if type(fn) == "function" then
                local ok, v = pcall(fn)
                if ok and v then
                    local x, y, z = v.X or v.x, v.Y or v.y, v.Z or v.z
                    x, y, z = tonumber(x), tonumber(y), tonumber(z)
                    if x and y and z then
                        local len = math.sqrt(x * x + y * y + z * z)
                        if len > 0.001 then
                            local pitch = math.deg(math.asin(bound(y / len, -1, 1)))
                            return pitch, math.deg(atan2(x, -z))
                        end
                    end
                end
            end
        end
        if aim and type(aim.get_camera_rotation) == "function" then
            local ok, mat = pcall(aim.get_camera_rotation)
            if ok and mat then
                local p, y = get_angles_from_matrix(mat)
                if p then return p, y end
            end
        end
        if rbx and type(rbx.camera) == "function" then
            local ok, cam = pcall(rbx.camera)
            if ok and cam then
                local good, mat = pcall(function() return cam:camera_rotation() end)
                if good and mat then return get_angles_from_matrix(mat) end
            end
        end
        return nil
    end
    local function make_vector(x, y, z)
        if type(Vector3) == "function" or type(Vector3) == "table" then
            local ok, v = pcall(Vector3, x, y, z)
            if ok and v then return v end
        end
        if type(Vector3) == "table" then
            local ctor = Vector3.new or Vector3.New
            if type(ctor) == "function" then
                local ok, v = pcall(ctor, x, y, z)
                if ok and v then return v end
            end
        end
        return { X = x, Y = y, Z = z, x = x, y = y, z = z, [1] = x, [2] = y, [3] = z }
    end
    local function build_rotation_matrix(p, y)
        local rp = math.rad(bound(p, -89, 89))
        local ry = math.rad(y)
        local sp, cp = math.sin(rp), math.cos(rp)
        local sy, cy = math.sin(ry), math.cos(ry)
        -- LookVector = { cp * sy, sp, -cp * cy }; Col 3 (Back) = -LookVector; Col 1 (Right) = { cy, 0, sy }
        local rx, ry_c, rz = cy, 0, sy
        local zx, zy, zz = -cp * sy, -sp, cp * cy
        -- Col 2 (Up) = cross(Back, Right)
        local ux = -sp * sy
        local uy = cp
        local uz = sp * cy
        return {
            rx, ux, zx,
            ry_c, uy, zy,
            rz, uz, zz,
        }
    end
    local function turn_to(p, y)
        -- Exact Infernal path first when available.
        if camera then
            local pos_fn = camera.get_position or camera.GetPosition
            local look = camera.look_at or camera.LookAt
            if type(pos_fn) == "function" and type(look) == "function" then
                local ok, c = pcall(pos_fn)
                if ok and c then
                    local cx, cy, cz = c.X or c.x, c.Y or c.y, c.Z or c.z
                    cx, cy, cz = tonumber(cx), tonumber(cy), tonumber(cz)
                    if cx and cy and cz then
                        local rp, ry = math.rad(bound(p, -89, 89)), math.rad(y)
                        local dx = math.cos(rp) * math.sin(ry)
                        local dy = math.sin(rp)
                        local dz = -math.cos(rp) * math.cos(ry)
                        local called, result = pcall(look,
                            cx + dx * 100, cy + dy * 100, cz + dz * 100, 1)
                        if called and result ~= false then return true end
                    end
                end
            end
        end
        -- Direct Blueberry camera rotation matrix (no Vector3/camPos dependency).
        local rot_mat = build_rotation_matrix(p, y)
        if aim and type(aim.set_camera_rotation) == "function" then
            local done, result = pcall(aim.set_camera_rotation, rot_mat)
            if done and result ~= false then return true end
        end
        -- Fallback via aim.look_at_matrix when direct matrix call fails.
        if aim and type(aim.get_camera_position) == "function"
            and type(aim.look_at_matrix) == "function"
            and type(aim.set_camera_rotation) == "function"
        then
            local ok, pos = pcall(aim.get_camera_position)
            if ok and pos then
                local x, py, z = pos.X or pos.x, pos.Y or pos.y, pos.Z or pos.z
                x, py, z = tonumber(x), tonumber(py), tonumber(z)
                if x and py and z then
                    local rp, ry = math.rad(bound(p, -89, 89)), math.rad(y)
                    local target = make_vector(
                        x + math.cos(rp) * math.sin(ry) * 100,
                        py + math.sin(rp) * 100,
                        z - math.cos(rp) * math.cos(ry) * 100)
                    if target then
                        local good, mat = pcall(aim.look_at_matrix, pos, target)
                        if good and mat then
                            local done, result = pcall(aim.set_camera_rotation, mat)
                            if done and result ~= false then return true end
                        end
                    end
                end
            end
        end
        -- Documented Camera instance fallback.
        if rbx and type(rbx.camera) == "function" then
            local ok, cam = pcall(rbx.camera)
            if ok and cam and type(cam.set_camera_rotation) == "function" then
                local done, result = pcall(function() return cam:set_camera_rotation(rot_mat) end)
                if done and result ~= false then return true end
            end
        end
        return false
    end
    local function clear_tracking()
        st.prev_p, st.prev_y = nil, nil
        st.mx, st.my, st.ux, st.uy = nil, nil, 0, 0
        st.debt_p, st.debt_y = 0, 0
        st.cal_px, st.cal_py, st.cal_dx, st.cal_dy = 0, 0, 0, 0
        st.shooting, st.fire_end = false, 0
        pending_p, pending_y = 0, 0
    end
    function M.reset()
        clear_tracking()
        st.status = "reset"
    end
    -- Tell RCS about our own aimbot turn so it isn't mistaken for recoil.
    function M.aim_turn(matrix)
        local p, y = get_angles_from_matrix(matrix)
        if p then
            st.prev_p, st.prev_y = p, y
            st.cal_dirty = true
            st.debt_p, st.debt_y = 0, 0
            pending_p, pending_y = 0, 0
        end
    end
    -- Compatibility with the source module's script_move(pre_pitch, pre_yaw).
    function M.script_move(pre_p, pre_y)
        if pre_p == nil or pre_y == nil then return end
        local p, y = M.angles()
        if p then
            pending_p = pending_p + (p - pre_p)
            pending_y = pending_y + wrap(y - pre_y)
            st.cal_dirty = true
        end
    end
    local function sample_cursor()
        local x, y = read_cursor()
        if not x then
            st.mx, st.my = nil, nil
            st.blind_x, st.blind_y = true, true
            return
        end
        if st.mx then
            local dx, dy = x - st.mx, y - st.my
            if math.abs(dx) < CURSOR_JUMP_PX and math.abs(dy) < CURSOR_JUMP_PX then
                st.ux, st.uy = st.ux + dx, st.uy + dy
            end
        end
        st.mx, st.my = x, y
        -- IMPORTANT: use actual viewport dimensions, never mouse position, here.
        local sw, sh = screen_size()
        if sw and sh then
            st.blind_x = x <= EDGE_PX or x >= sw - 1 - EDGE_PX
            st.blind_y = y <= EDGE_PX or y >= sh - 1 - EDGE_PX
        else
            st.blind_x, st.blind_y = false, false
        end
    end
    local function calibrate(now, dp, dy)
        st.cal_px, st.cal_py = st.cal_px + st.ux, st.cal_py + st.uy
        st.cal_dx, st.cal_dy = st.cal_dx + dy, st.cal_dy + dp
        if now - st.cal_t < CAL_WINDOW_MS then return end
        if not st.cal_dirty and not st.blind_x and math.abs(st.cal_px) >= CAL_MIN_PX then
            local ratio = st.cal_dx / st.cal_px
            if ratio > 0.005 and ratio < 1 then
                st.sens_x = st.sens_x * 0.8 + ratio * 0.2
            end
        end
        if not st.cal_dirty and not st.blind_y and math.abs(st.cal_py) >= CAL_MIN_PX then
            local ratio = st.cal_dy / st.cal_py
            if ratio < -0.005 and ratio > -1 then
                st.sens_y = st.sens_y * 0.8 + ratio * 0.2
            end
        end
        st.cal_t = now
        st.cal_px, st.cal_py, st.cal_dx, st.cal_dy = 0, 0, 0, 0
        st.cal_dirty = false
    end
    local function get_smooth_alpha(dt)
        local smooth_pct = bound(tonumber(S.rcs_smooth) or 35, 0, 100)
        local smooth_t = smooth_pct / 100
        -- 0% = 180/s (near instant snap), 50% = 60/s (crisp smooth), 100% = 20/s (gradual smooth glide without excessive early kick climb)
        local rate = 180 * ((20 / 180) ^ smooth_t)
        return bound(1 - math.exp(-rate * dt), 0.05, 0.98)
    end
    local function glide(p, y, alpha)
        alpha = alpha or SMOOTH
        if S.rcs_sideways ~= true then
            st.debt_y = 0
        end
        local ap, ay = st.debt_p * alpha, st.debt_y * alpha
        st.debt_p, st.debt_y = st.debt_p - ap, st.debt_y - ay
        local tp, ty = bound(p + ap, -89, 89), y + ay
        if turn_to(tp, ty) then
            st.prev_p, st.prev_y, st.cal_dirty = tp, ty, true
        else
            st.prev_p, st.prev_y = p, y
            st.debt_p, st.debt_y = 0, 0
            st.status = "camera turn failed"
        end
    end
    function M.tick()
        if not _G.FallenMenuReady or S.rcs_enabled ~= true then
            clear_tracking()
            st.last_tick_ms = nil
            st.status = S.rcs_enabled == true and "waiting for menu loader" or "disabled"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        if S.visible == true then
            clear_tracking()
            st.last_tick_ms = nil
            st.status = "paused (menu open)"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        if type(FALLEN_LOCAL_HOLDING_GUN) == "function" and FALLEN_LOCAL_HOLDING_GUN() ~= true then
            clear_tracking()
            st.last_tick_ms = nil
            st.status = "waiting for firearm"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        local now = now_ms()
        local dt = st.last_tick_ms and bound((now - st.last_tick_ms) / 1000, 0.001, 0.05) or (1 / 60)
        st.last_tick_ms = now
        local smooth_alpha = get_smooth_alpha(dt)
        local held = key_down(LMB)
        if held then st.fire_end = now + AFTER_FIRE_MS end
        sample_cursor()
        local p, y = M.angles()
        if p == nil or y == nil then
            st.status = "camera angle API unavailable"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        if not st.prev_p then
            st.prev_p, st.prev_y = p, y
            st.ux, st.uy = 0, 0
            st.shooting = held
            st.status = held and "tracking shot" or "ready"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        if held and not st.shooting then
            -- Start a spray from the current view; don't undo a pre-shot mouse turn.
            st.prev_p, st.prev_y = p, y
            st.ux, st.uy = 0, 0
            st.debt_p, st.debt_y = 0, 0
        end
        st.shooting = held
        local dp = (p - st.prev_p) - pending_p
        local dy = wrap(y - st.prev_y) - pending_y
        local owed = math.abs(st.debt_p) + math.abs(st.debt_y) > 0.003
        if math.abs(dp) < 1e-4 and math.abs(dy) < 1e-4 then
            if owed then glide(p, y, smooth_alpha) end
            st.status = held and "tracking shot" or "ready"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        pending_p, pending_y = 0, 0
        if now > st.fire_end then
            if owed then
                glide(p, y, smooth_alpha)
                st.ux, st.uy = 0, 0
                _G.FALLEN_RCS_STATUS = st.status
                return
            end
            st.debt_p, st.debt_y = 0, 0
            calibrate(now, dp, dy)
            st.prev_p, st.prev_y, st.ux, st.uy = p, y, 0, 0
            st.status = held and "tracking shot" or "ready"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        -- Camera movement minus estimated manual mouse movement = recoil.
        local recoil_p = dp - st.uy * st.sens_y
        local recoil_y = dy - st.ux * st.sens_x
        local manual_x = math.abs(st.ux) >= USER_PX_X
        local manual_y = math.abs(st.uy) >= USER_PX_Y
        st.ux, st.uy = 0, 0
        if math.abs(recoil_p) > MAX_RECOIL_DEG or math.abs(recoil_y) > MAX_RECOIL_DEG then
            st.prev_p, st.prev_y = p, y
            st.debt_p, st.debt_y = 0, 0
            st.status = "large camera jump ignored"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        local strength = bound(tonumber(S.rcs_strength) or 100, 0, 100) / 100
        local humanize = bound(tonumber(S.rcs_humanize) or 0, 0, 100) / 100
        if humanize > 0 then
            if now >= st.last_roll then
                st.last_roll = now + 90 + math.random() * 110
                st.human_roll = (math.random() * 2 - 1) * 0.14
            end
            strength = bound(strength * (1 + humanize * st.human_roll), 0, 1.25)
        end
        local fix_p, fix_y
        if st.blind_y then
            fix_p = dp > 0 and -dp * strength or 0
        elseif manual_y then
            fix_p = 0
        else
            fix_p = -recoil_p * strength
        end
        if S.rcs_sideways ~= true or st.blind_x or manual_x then
            fix_y = 0
            st.debt_y = 0
        else
            fix_y = -recoil_y * strength
        end
        local owe_p, owe_y = st.debt_p + fix_p, st.debt_y + fix_y
        fix_p, fix_y = owe_p * smooth_alpha, owe_y * smooth_alpha
        st.debt_p, st.debt_y = owe_p - fix_p, owe_y - fix_y
        if math.abs(fix_p) + math.abs(fix_y) < 0.002 then
            st.prev_p, st.prev_y = p, y
            st.status = "tracking shot"
            _G.FALLEN_RCS_STATUS = st.status
            return
        end
        local tp, ty = bound(p + fix_p, -89, 89), y + fix_y
        if turn_to(tp, ty) then
            -- Remember the requested direction, not a potentially delayed read-back.
            st.prev_p, st.prev_y, st.cal_dirty = tp, ty, true
            st.status = "compensating recoil"
        else
            st.prev_p, st.prev_y = p, y
            st.debt_p, st.debt_y = 0, 0
            st.status = "camera turn failed"
        end
        _G.FALLEN_RCS_STATUS = st.status
    end
    return M
end)()

function FALLEN_CUSTOM_AIMBOT_TICK()
    -- Aimbot removed cleanly: keep lock cleared even if an old config enables aim_enabled.
    S.aim_enabled = false
    fap_clear_lock()
end


hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    local ok =
        pcall(
            FALLEN_CUSTOM_AIMBOT_TICK
        )

    if not ok then
        -- Never spam the console from an aim render callback.
        fap_clear_lock()
    end
end)

-- RCS runs after the Aimbot camera callback so both use the same
-- render-frame order. Generation guard retires old callbacks on reinject.
hooks.on_render(function()
    if _G.FALLEN_RCS_VERSION ~= FALLEN_RCS_VERSION then return end
    local ok, err = pcall(FALLEN_RCS.tick)
    if not ok then
        _G.FALLEN_RCS_STATUS = "runtime error"
        _G.FALLEN_RCS_LAST_ERROR = tostring(err)
        if not _G.FALLEN_RCS_ERROR_PRINTED then
            _G.FALLEN_RCS_ERROR_PRINTED = true
            pcall(print, "[Fallen-lua] No Recoil error: " .. tostring(err))
        end
    end
end)


function FALLEN_SILENT_NORMALIZE_KEY(
    value
)
    local out =
        string.lower(
            tostring(
                value
                or ""
            )
        )

    return string.gsub(
        out,
        "[^%w]",
        ""
    )
end


function FALLEN_SILENT_LIVE_SECTION()
    if not cheat then
        return nil
    end

    return cheat.silent_aim
end


function FALLEN_SILENT_SECTION_KEYS()
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa
        or type(sa._keys) ~= "function"
    then
        return nil
    end

    local ok, keys =
        pcall(function()
            return sa:_keys()
        end)

    if ok
        and type(keys) == "table"
    then
        return keys
    end

    return nil
end


function FALLEN_SILENT_KEY_TYPE(
    key
)
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa
        or not key
        or type(sa._type) ~= "function"
    then
        return nil
    end

    local ok, value =
        pcall(function()
            return sa:_type(key)
        end)

    if ok then
        return tostring(
            value
            or ""
        )
    end

    return nil
end


function FALLEN_SILENT_FIND_LIVE_KEY(
    purpose
)
    A.silent_live_keys =
        A.silent_live_keys
        or {}

    local cached =
        A.silent_live_keys[purpose]

    if cached then
        return cached
    end

    local keys =
        FALLEN_SILENT_SECTION_KEYS()

    local wanted = nil

    if purpose == "sticky" then
        wanted = {
            "sticky_aim",
            "stickyaim",
            "sticky",
            "sticky_target",
            "stickytarget",
            "target_lock",
            "targetlock",
            "lock_target",
            "locktarget",
        }
    elseif purpose == "max_distance" then
        wanted = {
            "max_distance",
            "maxdistance",
            "max_dist",
            "maxdist",
            "target_distance",
            "targetdistance",
            "distance",
            "max_range",
            "maxrange",
            "range",
        }
    elseif purpose == "team_check" then
        wanted = {
            "team_check",
            "teamcheck",
        }
    elseif purpose == "target_part" then
        wanted = {
            "target_part",
            "targetpart",
            "hit_part",
            "hitpart",
        }
    elseif purpose == "magic_bullet" then
        wanted = {
            "magic_bullet",
            "magicbullet",
        }
    elseif purpose == "enabled" then
        wanted = {
            "enabled",
        }
    elseif purpose == "key" then
        wanted = {
            "key",
            "aim_key",
            "aimkey",
            "silent_key",
            "silentkey",
            "hotkey",
            "bind",
            "keybind",
        }
    elseif purpose == "key_mode" then
        wanted = {
            "key_mode",
            "keymode",
            "bind_mode",
            "bindmode",
        }
    elseif purpose == "fov" then
        wanted = {
            "fov",
            "fov_size",
            "fovsize",
        }
    elseif purpose == "fov_only" then
        wanted = {
            "fov_enabled",
            "fovenabled",
            "enabled_fov",
            "enabledfov",
            "fov_only",
            "fovonly",
            "use_fov",
            "usefov",
            "fov_check",
            "fovcheck",
            "check_fov",
            "checkfov",
            "limit_fov",
            "limitfov",
            "fov_limit",
            "fovlimit",
        }
    end

    if type(wanted) ~= "table" then
        return nil
    end

    -- _keys() is the preferred source of truth. If this build does not
    -- expose it for some reason, fall back to the documented/common field
    -- names and let the protected assignment decide whether the field exists.
    if type(keys) ~= "table" then
        if purpose == "enabled" then
            return "enabled"
        elseif purpose == "team_check" then
            return "team_check"
        elseif purpose == "target_part" then
            return "target_part"
        elseif purpose == "magic_bullet" then
            return "magic_bullet"
        elseif purpose == "sticky" then
            return "sticky_aim"
        elseif purpose == "max_distance" then
            return "max_distance"
        elseif purpose == "key" then
            return "key"
        elseif purpose == "key_mode" then
            return "key_mode"
        elseif purpose == "fov" then
            return "fov"
        elseif purpose == "fov_only" then
            local sa =
                FALLEN_SILENT_LIVE_SECTION()

            if sa then
                local probes = {
                    "fov_enabled",
                    "fov_only",
                    "use_fov",
                    "fov_check",
                    "fov_limit",
                }

                for _, probe in ipairs(probes) do
                    local ok_probe, probe_value =
                        pcall(function()
                            return sa[probe]
                        end)

                    if ok_probe
                        and type(probe_value) == "boolean"
                    then
                        return probe
                    end
                end
            end

            return nil
        end

        return nil
    end

    -- Exact/alias pass first.
    for _, candidate in ipairs(wanted) do
        local cn =
            FALLEN_SILENT_NORMALIZE_KEY(
                candidate
            )

        for _, key in ipairs(keys) do
            local kn =
                FALLEN_SILENT_NORMALIZE_KEY(
                    key
                )

            if kn == cn then
                A.silent_live_keys[purpose] =
                    tostring(key)

                return tostring(key)
            end
        end
    end

    -- Semantic fallback, still constrained to real keys from _keys().
    for _, key in ipairs(keys) do
        local raw =
            tostring(key)

        local kn =
            FALLEN_SILENT_NORMALIZE_KEY(
                raw
            )

        local match = false

        if purpose == "sticky" then
            match =
                string.find(
                    kn,
                    "sticky",
                    1,
                    true
                ) ~= nil
                or (
                    string.find(
                        kn,
                        "target",
                        1,
                        true
                    )
                    and string.find(
                        kn,
                        "lock",
                        1,
                        true
                    )
                )
        elseif purpose == "max_distance" then
            match =
                (
                    string.find(
                        kn,
                        "max",
                        1,
                        true
                    )
                    and (
                        string.find(
                            kn,
                            "dist",
                            1,
                            true
                        )
                        or string.find(
                            kn,
                            "range",
                            1,
                            true
                        )
                    )
                )
                or kn == "distance"
                or kn == "range"
        elseif purpose == "fov_only" then
            local has_fov =
                string.find(
                    kn,
                    "fov",
                    1,
                    true
                ) ~= nil

            local has_toggle_word =
                string.find(
                    kn,
                    "enable",
                    1,
                    true
                ) ~= nil
                or string.find(
                    kn,
                    "only",
                    1,
                    true
                ) ~= nil
                or string.find(
                    kn,
                    "use",
                    1,
                    true
                ) ~= nil
                or string.find(
                    kn,
                    "check",
                    1,
                    true
                ) ~= nil
                or string.find(
                    kn,
                    "limit",
                    1,
                    true
                ) ~= nil

            match =
                has_fov
                and has_toggle_word
        end

        if match then
            local field_type =
                FALLEN_SILENT_KEY_TYPE(
                    raw
                )

            if purpose == "sticky" then
                if field_type == nil
                    or field_type == ""
                    or field_type == "bool"
                then
                    A.silent_live_keys[purpose] =
                        raw

                    return raw
                end
            elseif purpose == "max_distance" then
                if field_type == nil
                    or field_type == ""
                    or field_type == "int"
                    or field_type == "float"
                then
                    A.silent_live_keys[purpose] =
                        raw

                    return raw
                end
            elseif purpose == "fov_only" then
                if field_type == nil
                    or field_type == ""
                    or field_type == "bool"
                then
                    A.silent_live_keys[purpose] =
                        raw

                    return raw
                end
            end
        end
    end

    return nil
end


function FALLEN_SILENT_READ_FIELD(
    purpose
)
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa then
        return nil
    end

    local key =
        FALLEN_SILENT_FIND_LIVE_KEY(
            purpose
        )

    if not key then
        return nil
    end

    local ok, value =
        pcall(function()
            return sa[key]
        end)

    if ok then
        return value
    end

    return nil
end


function FALLEN_SILENT_WRITE_FIELD(
    purpose,
    value
)
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa then
        return false
    end

    local key =
        FALLEN_SILENT_FIND_LIVE_KEY(
            purpose
        )

    if not key then
        return false
    end

    local ok =
        pcall(function()
            sa[key] =
                value
        end)

    return ok == true
end


function FALLEN_SILENT_KEYBIND_CACHE()
    if not cheat or not cheat.keybinds then
        return nil
    end

    local kb = cheat.keybinds
    local cache = A.silent_keybind_cache

    if type(cache) == "table" and cache.owner == kb then
        return cache
    end

    cache = {
        owner = kb,
        toggled = {},
        active = {},
    }

    local seen_toggled = {}
    local seen_active = {}

    local function add(list, seen, raw)
        raw = tostring(raw or "")
        if raw ~= "" and not seen[raw] then
            seen[raw] = true
            list[#list + 1] = raw
        end
    end

    if type(kb._keys) == "function" then
        local ok, keys = pcall(function() return kb:_keys() end)
        if ok and type(keys) == "table" then
            for i = 1, #keys do
                local raw = tostring(keys[i])
                local normalized = FALLEN_SILENT_NORMALIZE_KEY(raw)
                if string.find(normalized, "silent", 1, true) then
                    if string.find(normalized, "toggled", 1, true) then
                        add(cache.toggled, seen_toggled, raw)
                    elseif string.find(normalized, "active", 1, true) then
                        add(cache.active, seen_active, raw)
                    end
                end
            end
        end
    end

    -- Known fallbacks cost nothing and cover builds without _keys().
    add(cache.toggled, seen_toggled, "silent_aim_toggled")
    add(cache.toggled, seen_toggled, "silent_toggled")
    add(cache.active, seen_active, "silent_aim_active")
    add(cache.active, seen_active, "silent_active")

    A.silent_keybind_cache = cache
    return cache
end


function FALLEN_SILENT_CLEAR_TOGGLE_LATCH()
    if not cheat or not cheat.keybinds then
        return
    end

    local cache = FALLEN_SILENT_KEYBIND_CACHE()
    if not cache then return end

    local kb = cheat.keybinds

    for i = 1, #cache.toggled do
        local raw = cache.toggled[i]
        pcall(function() kb[raw] = false end)
    end

    for i = 1, #cache.active do
        local raw = cache.active[i]
        pcall(function() kb[raw] = false end)
    end
end


function FALLEN_SILENT_FORCE_HOLD()
    -- Preserve the old HOLD default, but respect a selected Toggle bind.
    -- The stock API documents 0 = Hold, 1 = Toggle.
    local toggled_mode = S.silent_bind_mode == "Toggle"
    FALLEN_SILENT_WRITE_FIELD("key_mode", toggled_mode and 1 or 0)

    if not cheat or not cheat.keybinds or toggled_mode then
        return
    end

    local cache = FALLEN_SILENT_KEYBIND_CACHE()
    if not cache then return end

    local kb = cheat.keybinds
    for i = 1, #cache.toggled do
        local raw = cache.toggled[i]
        pcall(function() kb[raw] = false end)
    end
end

function FALLEN_SILENT_SET_ENABLED(
    value
)
    value =
        value == true

    S.silent_enabled =
        value

    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa then
        return
    end

    -- Make sure the selected bind is present before touching the master.
    FALLEN_SILENT_SET_KEY(
        S.silent_key
    )

    FALLEN_SILENT_FORCE_HOLD()

    -- THIS is the real stock feature master.
    if cheat
        and type(cheat.enable) == "function"
    then
        pcall(function()
            cheat.enable(
                "silent_aim",
                value
            )
        end)
    end

    -- cheat.enable can alter keybind state; restore the known-good HOLD setup
    -- immediately after changing the master.
    FALLEN_SILENT_SET_KEY(
        S.silent_key
    )

    FALLEN_SILENT_FORCE_HOLD()

    FALLEN_SILENT_WRITE_FIELD(
        "enabled",
        value
    )

    FALLEN_SILENT_WRITE_FIELD(
        "method",
        2
    )

    FALLEN_SILENT_CLEAR_TOGGLE_LATCH()

    A.silent_api_last_enabled =
        value
end


function FALLEN_SILENT_SET_MAGIC_BULLET(
    value
)
    value =
        value == true

    S.silent_magic_bullet =
        value

    FALLEN_SILENT_WRITE_FIELD(
        "magic_bullet",
        value
    )
end


function FALLEN_SHARED_AIM_SECTION()
    -- Silent FOV mirrors ONLY the stock Aimbot FOV visual controls.
    -- This does not enable stock Aimbot and does not touch its targeting logic.
    if cheat
        and cheat.aimbot
    then
        return cheat.aimbot
    end

    return nil
end


function FALLEN_SILENT_SET_TEAM_CHECK(
    value
)
    value =
        value == true

    S.silent_team_check =
        value

    -- Mirror into silent_aim too when this build exposes the same field.
    FALLEN_SILENT_WRITE_FIELD(
        "team_check",
        value
    )
end


function FALLEN_SILENT_SET_STICKY(
    value
)
    value =
        value == true

    S.silent_sticky_aim =
        value

    FALLEN_SILENT_WRITE_FIELD(
        "sticky",
        value
    )
end


function FALLEN_SILENT_SET_MAX_DISTANCE(
    value
)
    local distance =
        math.floor(
            clamp(
                tonumber(value)
                or 1200,
                50,
                3000
            )
            + 0.5
        )

    S.silent_max_dist =
        distance

    -- Mirror to silent section too if available.
    FALLEN_SILENT_WRITE_FIELD(
        "max_distance",
        distance
    )
end


function FALLEN_SILENT_SET_TARGET_PART(
    value
)
    local part =
        tostring(
            value
            or "Head"
        )

    local index = 0

    if part == "Torso" then
        index = 1
    elseif part == "Closest"
        or part == "Feet"
    then
        index = 2
        part = "Closest"
    end

    S.silent_target_part =
        part

    -- Some builds also expose target_part inside silent_aim; mirror it.
    FALLEN_SILENT_WRITE_FIELD(
        "target_part",
        index
    )
end


function FALLEN_SILENT_SET_KEY(
    value
)
    local vk =
        math.floor(
            clamp(
                tonumber(value)
                or 0,
                0,
                255
            )
            + 0.5
        )

    S.silent_key =
        vk

    FALLEN_SILENT_WRITE_FIELD(
        "key",
        vk
    )
end


function FALLEN_FOV_BOOL_FIELD_IS_CANDIDATE(
    section,
    raw_key
)
    local raw =
        tostring(
            raw_key
            or ""
        )

    local kn =
        FALLEN_SILENT_NORMALIZE_KEY(
            raw
        )

    if string.find(
        kn,
        "fov",
        1,
        true
    ) == nil
    then
        return false
    end

    -- Do not touch presentation/detail booleans that are not the master FOV switch.
    local reject_words = {
        "color",
        "glow",
        "filled",
        "fill",
        "rainbow",
        "gradient",
        "style",
        "alpha",
    }

    for _, word in ipairs(reject_words) do
        if string.find(
            kn,
            word,
            1,
            true
        ) ~= nil
        then
            return false
        end
    end

    local field_type = nil

    if section
        and type(section._type) == "function"
    then
        local ok_type, t =
            pcall(function()
                return section:_type(
                    raw
                )
            end)

        if ok_type then
            field_type =
                tostring(
                    t
                    or ""
                ):lower()
        end
    end

    if field_type ~= nil
        and field_type ~= ""
        and field_type ~= "bool"
    then
        return false
    end

    -- If _type is unavailable, verify the live value is actually boolean.
    if field_type == nil
        or field_type == ""
    then
        local ok_value, current =
            pcall(function()
                return section[raw]
            end)

        if ok_value
            and current ~= nil
            and type(current) ~= "boolean"
        then
            return false
        end
    end

    local toggle_words = {
        "show",
        "enable",
        "enabled",
        "use",
        "check",
        "draw",
        "visible",
        "limit",
        "only",
        "active",
    }

    for _, word in ipairs(toggle_words) do
        if string.find(
            kn,
            word,
            1,
            true
        ) ~= nil
        then
            return true
        end
    end

    -- Some builds may simply expose a boolean named "aimbot_fov".
    return
        kn == "aimbotfov"
        or kn == "silentfov"
        or kn == "fov"
end


function FALLEN_FOV_WRITE_ALL_BOOL_FIELDS(
    section,
    value,
    section_name
)
    if not section then
        return {}
    end

    local changed = {}

    local keys = nil

    if type(section._keys) == "function" then
        local ok_keys, out =
            pcall(function()
                return section:_keys()
            end)

        if ok_keys
            and type(out) == "table"
        then
            keys = out
        end
    end

    if type(keys) == "table" then
        for _, raw_key in ipairs(keys) do
            local raw =
                tostring(raw_key)

            if FALLEN_FOV_BOOL_FIELD_IS_CANDIDATE(
                section,
                raw
            )
            then
                local ok_write =
                    pcall(function()
                        section[raw] =
                            value
                    end)

                if ok_write then
                    changed[
                        #changed + 1
                    ] =
                        tostring(
                            section_name
                            or "section"
                        )
                        .. "."
                        .. raw
                end
            end
        end
    end

    return changed
end


function FALLEN_SILENT_SET_FOV_ENABLED(
    value
)
    value =
        value == true

    S.silent_fov_enabled =
        value

    -- Keep custom Aimbot FOV completely independent.
    -- Silent must never mutate S.aim_fov_enabled.

    local changed_any =
        false

    local aimbot =
        FALLEN_SHARED_AIM_SECTION()

    local a_fields =
        FALLEN_FOV_WRITE_ALL_BOOL_FIELDS(
            aimbot,
            value,
            "aimbot"
        )

    if #a_fields > 0 then
        changed_any =
            true
    end

    local silent =
        FALLEN_SILENT_LIVE_SECTION()

    local s_fields =
        FALLEN_FOV_WRITE_ALL_BOOL_FIELDS(
            silent,
            value,
            "silent_aim"
        )

    if #s_fields > 0 then
        changed_any =
            true
    end

    -- Documented fallback for builds where _keys() is unavailable.
    if not changed_any
        and aimbot
    then
        pcall(function()
            aimbot.show_fov =
                value
        end)
    end

    return true
end


function FALLEN_SILENT_SET_FOV(
    value
)
    local fov =
        math.floor(
            clamp(
                tonumber(value)
                or 180,
                10,
                600
            )
            + 0.5
        )

    S.silent_fov =
        fov

    -- Silent target FOV.
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if sa then
        pcall(function()
            sa.fov =
                fov
        end)
    end

    -- Our Aimbot remains custom and is NOT enabled/controlled here.
    -- The stock Aimbot FOV number is touched only as a visual radius mirror.
    if S.silent_fov_enabled == true then
        FALLEN_SYNC_STOCK_FOV_VISUAL(
            fov,
            FALLEN_SILENT_FOV_COLOR()
        )
    end

    FALLEN_SILENT_SET_FOV_ENABLED(
        S.silent_fov_enabled == true
    )
end


function FALLEN_SILENT_UI_VALUE_CHANGED(
    key,
    value
)
    key =
        tostring(
            key
            or ""
        )

    if key == "silent_enabled" then
        FALLEN_SILENT_SET_ENABLED(
            value == true
        )

        return
    end

    if key == "silent_team_check" then
        FALLEN_SILENT_SET_TEAM_CHECK(
            value
        )

        return
    end

    if key == "silent_sticky_aim" then
        FALLEN_SILENT_SET_STICKY(
            value
        )

        return
    end

    if key == "silent_max_dist" then
        FALLEN_SILENT_SET_MAX_DISTANCE(
            value
        )

        return
    end

    if key == "silent_target_part" then
        FALLEN_SILENT_SET_TARGET_PART(
            value
        )

        return
    end

    if key == "silent_fov_enabled" then
        FALLEN_SILENT_SET_FOV_ENABLED(
            value
        )

        return
    end

    if key == "silent_fov" then
        FALLEN_SILENT_SET_FOV(
            value
        )

        return
    end

    if key == "silent_key" then
        FALLEN_SILENT_SET_KEY(
            value
        )

        return
    end

    if key == "silent_magic_bullet" then
        FALLEN_SILENT_SET_MAGIC_BULLET(
            value == true
        )

        return
    end
end


function FALLEN_SILENT_SYNC_UI_FROM_LIVE()
    -- Silent reads only from cheat.silent_aim. Never import anything from
    -- cheat.aimbot: our normal Aimbot is entirely custom/local.
    if not S.visible then
        local live_enabled =
            FALLEN_SILENT_READ_FIELD(
                "enabled"
            )

        if live_enabled ~= nil then
            S.silent_enabled =
                live_enabled == true
        end

        local live_team =
            FALLEN_SILENT_READ_FIELD(
                "team_check"
            )

        if live_team ~= nil then
            S.silent_team_check =
                live_team == true
        end

        local live_sticky =
            FALLEN_SILENT_READ_FIELD(
                "sticky"
            )

        if live_sticky ~= nil then
            S.silent_sticky_aim =
                live_sticky == true
        end

        local live_distance =
            tonumber(
                FALLEN_SILENT_READ_FIELD(
                    "max_distance"
                )
            )

        if live_distance then
            S.silent_max_dist =
                clamp(
                    live_distance,
                    50,
                    3000
                )
        end

        local live_part =
            tonumber(
                FALLEN_SILENT_READ_FIELD(
                    "target_part"
                )
            )

        if live_part ~= nil then
            if live_part == 1 then
                S.silent_target_part =
                    "Torso"
            elseif live_part == 2 then
                S.silent_target_part =
                    "Closest"
            else
                S.silent_target_part =
                    "Head"
            end
        end

        local live_key =
            tonumber(
                FALLEN_SILENT_READ_FIELD(
                    "key"
                )
            )

        if live_key ~= nil
            and not A.silent_bind_listening
        then
            S.silent_key =
                math.floor(
                    clamp(
                        live_key,
                        0,
                        255
                    )
                    + 0.5
                )
        end

        local live_fov =
            tonumber(
                FALLEN_SILENT_READ_FIELD(
                    "fov"
                )
            )

        if live_fov then
            S.silent_fov =
                clamp(
                    live_fov,
                    10,
                    600
                )
        end

        local magic =
            FALLEN_SILENT_READ_FIELD(
                "magic_bullet"
            )

        if magic ~= nil then
            S.silent_magic_bullet =
                magic == true
        end
    end
end


function FALLEN_SILENT_TICK()
    local sa =
        FALLEN_SILENT_LIVE_SECTION()

    if not sa then
        return
    end

    local bind_vk =
        math.floor(
            tonumber(S.silent_key)
            or 0
        )

    local master_on =
        S.silent_enabled == true

    local should_active =
        false

    local toggle_latch =
        false

    if bind_vk > 0 then
        local phys = FALLEN_BIND_ACTIVE("silent")
        should_active = master_on and phys
        toggle_latch = (S.silent_bind_mode == "Toggle") and should_active or false
    else
        -- key == 0 ("None"): always active when master toggle is ON.
        should_active = master_on
        toggle_latch = master_on
        A.bind_latch_silent = master_on
        A.bind_prev_silent = false
    end

    if A.silent_method_synced ~= true then
        pcall(function()
            sa.method = 2
        end)
        A.silent_method_synced = true
    end

    local want_km = (bind_vk <= 0 or S.silent_bind_mode == "Toggle") and 1 or 0
    if A.silent_last_km ~= want_km then
        FALLEN_SILENT_WRITE_FIELD("key_mode", want_km)
        A.silent_last_km = want_km
    end

    if A.silent_api_last_enabled ~= master_on then
        if cheat and type(cheat.enable) == "function" then
            pcall(cheat.enable, "silent_aim", master_on)
        end
        pcall(function() sa.enabled = master_on end)
        A.silent_api_last_enabled = master_on
    elseif S.visible then
        pcall(function()
            sa.enabled = master_on
            sa.magic_bullet = S.silent_magic_bullet == true
        end)
    end

    local now = tick()
    if cheat and cheat.keybinds then
        local kb_dirty =
            A.silent_kb_last_toggled ~= toggle_latch
            or A.silent_kb_last_active ~= should_active
            or A.silent_kb_last_vk ~= bind_vk
            or (now - (tonumber(A.silent_kb_last_sync) or 0)) >= 0.50

        if kb_dirty then
            local cache = FALLEN_SILENT_KEYBIND_CACHE()
            if cache then
                local kb = cheat.keybinds
                for i = 1, #cache.toggled do
                    local raw = cache.toggled[i]
                    pcall(function() kb[raw] = toggle_latch end)
                end
                for i = 1, #cache.active do
                    local raw = cache.active[i]
                    pcall(function() kb[raw] = should_active end)
                end
            end
            A.silent_kb_last_toggled = toggle_latch
            A.silent_kb_last_active = should_active
            A.silent_kb_last_vk = bind_vk
            A.silent_kb_last_sync = now
        end
    end

    local want_fov_en = S.silent_fov_enabled == true
    local silent_runtime_fov =
        math.floor(
            clamp(
                tonumber(S.silent_fov)
                or 180,
                10,
                600
            )
            + 0.5
        )

    if A.silent_last_fov_en ~= want_fov_en then
        FALLEN_SILENT_SET_FOV_ENABLED(want_fov_en)
        A.silent_last_fov_en = want_fov_en
    end

    if A.silent_last_fov ~= silent_runtime_fov then
        pcall(function()
            sa.fov = silent_runtime_fov
        end)
        A.silent_last_fov = silent_runtime_fov
        if want_fov_en then
            FALLEN_SYNC_STOCK_FOV_VISUAL(
                silent_runtime_fov,
                FALLEN_SILENT_FOV_COLOR()
            )
            A.silent_last_fov_col_t = now
        end
    elseif want_fov_en
        and (
            S.visible
            or (now - (tonumber(A.silent_last_fov_col_t) or 0)) >= 0.50
        )
    then
        local fcol = FALLEN_SILENT_FOV_COLOR()
        local fsig = string.format(
            "%.3f:%.3f:%.3f:%.3f:%d",
            fcol[1] or 0,
            fcol[2] or 0,
            fcol[3] or 0,
            fcol[4] or 1,
            silent_runtime_fov
        )
        if A.silent_last_fov_sig ~= fsig then
            A.silent_last_fov_sig = fsig
            FALLEN_SYNC_STOCK_FOV_VISUAL(silent_runtime_fov, fcol)
        end
        A.silent_last_fov_col_t = now
    end

    if not S.visible then
        if now - (tonumber(A.silent_last_live_sync) or 0) >= 0.5 then
            A.silent_last_live_sync = now
            FALLEN_SILENT_SYNC_UI_FROM_LIVE()
        end
    end
end

function FALLEN_CUSTOM_FOV_CENTER()
    -- Primary: game crosshair position (camera center in first-person / aim lock).
    if type(crosshair_pos) == "function" then
        local ok, c =
            pcall(
                crosshair_pos
            )

        if ok and c then
            local x =
                tonumber(
                    c.X
                    or c.x
                    or c[1]
                )

            local y =
                tonumber(
                    c.Y
                    or c.y
                    or c[2]
                )

            if x and y and (x ~= 0 or y ~= 0) then
                return x, y
            end
        end
    end

    -- Fallback: mouse cursor in client coordinates.
    if type(mouse_pos) == "function" then
        local ok, mx, my =
            pcall(
                mouse_pos
            )

        if ok then
            mx = tonumber(mx)
            my = tonumber(my)
            if mx and my then
                return mx, my
            end
        end
    end

    -- Last fallback: screen center.
    local dims = nil

    pcall(function()
        dims =
            ScreenSize()
    end)

    if dims then
        local sw =
            tonumber(
                dims.Width
                or dims.X
            )

        local sh =
            tonumber(
                dims.Height
                or dims.Y
            )

        if sw and sh then
            return
                sw * 0.5,
                sh * 0.5
        end
    end

    return nil, nil
end


function FALLEN_SYNC_STOCK_FOV_VISUAL(
    radius,
    color
)
    -- This ONLY synchronizes the stock FOV VISUAL.
    -- It does not enable cheat.aimbot and does not touch its aim logic.
    radius =
        math.floor(
            clamp(
                tonumber(radius)
                or 180,
                10,
                600
            )
            + 0.5
        )

    color =
        color
        or { 1, 1, 1, 1 }

    -- The stock FOV circle uses the Aimbot FOV size field for drawing.
    if cheat
        and cheat.aimbot
    then
        pcall(function()
            cheat.aimbot.fov =
                radius
        end)
    end

    -- FOV color lives in esp_colors according to the custom API.
    if cheat
        and cheat.esp_colors
    then
        local rgba = {
            clamp(
                tonumber(color[1]) or 1,
                0,
                1
            ),
            clamp(
                tonumber(color[2]) or 1,
                0,
                1
            ),
            clamp(
                tonumber(color[3]) or 1,
                0,
                1
            ),
            clamp(
                tonumber(color[4]) or 1,
                0,
                1
            ),
        }

        pcall(function()
            cheat.esp_colors.fov =
                rgba
        end)

        -- Some builds use the same color for the aim/FOV line.
        pcall(function()
            cheat.esp_colors.aim_line =
                rgba
        end)
    end
end


function FALLEN_CUSTOM_DRAW_CIRCLE(
    cx,
    cy,
    radius,
    color,
    thickness
)
    local fn =
        DrawCircle

    if type(fn) ~= "function"
        and Drawing
        and type(Drawing.DrawCircle) == "function"
    then
        fn =
            Drawing.DrawCircle
    end

    if type(fn) ~= "function" then
        return false
    end

    pcall(
        fn,
        cx,
        cy,
        radius,
        color[1],
        color[2],
        color[3],
        color[4] or 1,
        thickness or 1
    )

    return true
end


function FALLEN_CUSTOM_DRAW_CIRCLE_FILLED(
    cx,
    cy,
    radius,
    color
)
    local fn =
        DrawCircleFilled

    if type(fn) ~= "function"
        and Drawing
        and type(Drawing.DrawCircleFilled) == "function"
    then
        fn =
            Drawing.DrawCircleFilled
    end

    if type(fn) ~= "function" then
        return false
    end

    pcall(
        fn,
        cx,
        cy,
        radius,
        color[1],
        color[2],
        color[3],
        color[4] or 1
    )

    return true
end


function FALLEN_DRAW_ONE_CUSTOM_FOV(
    enabled,
    radius,
    color,
    glow_enabled,
    glow_color,
    glow_strength,
    glow_spread,
    filled
)
    if enabled ~= true then
        return
    end

    local cx, cy =
        FALLEN_CUSTOM_FOV_CENTER()

    if not cx
        or not cy
    then
        return
    end

    radius =
        clamp(
            tonumber(radius)
            or 50,
            10,
            600
        )

    color =
        color
        or { 1, 1, 1, 1 }

    glow_color =
        glow_color
        or color

    if filled == true then
        FALLEN_CUSTOM_DRAW_CIRCLE_FILLED(
            cx,
            cy,
            radius,
            {
                color[1],
                color[2],
                color[3],
                (color[4] or 1)
                    * 0.075,
            }
        )
    end

    if glow_enabled == true then
        local strength =
            clamp(
                (tonumber(glow_strength) or 60) / 100,
                0,
                1
            )

        local spread =
            clamp(
                tonumber(glow_spread)
                or 6,
                1,
                12
            )

        local total_spread =
            spread * 3.0

        for layer = 0, 7 do
            local t =
                layer / 7

            local falloff =
                1 - t

            local gr =
                radius
                + t * total_spread

            local ga =
                (glow_color[4] or 1)
                * strength
                * falloff
                * falloff
                * 0.42

            FALLEN_CUSTOM_DRAW_CIRCLE(
                cx,
                cy,
                gr,
                {
                    glow_color[1],
                    glow_color[2],
                    glow_color[3],
                    ga,
                },
                1.15
                    + falloff * 0.55
            )
        end
    end

    FALLEN_CUSTOM_DRAW_CIRCLE(
        cx,
        cy,
        radius,
        color,
        1.25
    )
end


function FALLEN_DRAW_CUSTOM_FOVS()
    -- Aim FOV removed cleanly; keep Silent FOV independent.
    S.aim_fov_enabled = false

    -- Separate Silent FOV using its own radius/color/glow settings.
    FALLEN_DRAW_ONE_CUSTOM_FOV(
        S.silent_fov_enabled == true,
        S.silent_fov,
        FALLEN_SILENT_FOV_COLOR(),
        S.silent_fov_glow_enabled == true,
        FALLEN_SILENT_FOV_GLOW_COLOR(),
        S.silent_fov_glow_strength,
        S.silent_fov_glow_spread,
        S.silent_fov_filled == true
    )
end


hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    pcall(
        FALLEN_DRAW_CUSTOM_FOVS
    )
end)


-- Silent Aim bridge only keeps Raycast pinned and mirrors external cheat changes.
-- UI controls themselves write directly into cheat.silent_aim / cheat.enable.
hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    local ok, err =
        pcall(
            FALLEN_SILENT_TICK
        )

    if not ok then
        A.silent_last_error =
            A.silent_last_error
            or 0

        if tick() - A.silent_last_error > 2 then
            A.silent_last_error = tick()

            if type(warn) == "function" then
                warn(
                    SYS
                    .. "Silent Aim: "
                    .. tostring(err)
                )
            end
        end
    end
end)


FALLEN_BT = FALLEN_BT or {
    items = {},
    last_error = 0,
    local_name = nil,
    local_name_scan = 0,

    -- VFX impact detector.
    vfx_seen = {},
    vfx_prev_lmb = false,
    vfx_watch_until = 0,
    vfx_shot_time = nil,

    -- Saved camera/FOV states from the actual Mouse1 shot window.
    -- Impacts are validated against these snapshots so recoil after the shot
    -- cannot move the validation FOV away from the real impact.
    vfx_shot_views = {},
    vfx_shot_view_last = 0,
}

FALLEN_BT.vfx_seen =
    FALLEN_BT.vfx_seen
    or {}

FALLEN_BT.vfx_shot_views =
    FALLEN_BT.vfx_shot_views
    or {}


function FALLEN_BT_LOCAL_NAME()
    local now = tick()

    if FALLEN_BT.local_name
        and now - (FALLEN_BT.local_name_scan or 0) < 2
    then
        return FALLEN_BT.local_name
    end

    FALLEN_BT.local_name_scan = now

    local name = nil

    if players
        and type(players.get_local) == "function"
    then
        local ok, me = pcall(players.get_local)

        if ok and me then
            name =
                me.name
                or me.display_name
                or me.username
        end
    end

    if not name
        and rbx
        and type(rbx.local_player) == "function"
    then
        local ok, lp = pcall(rbx.local_player)

        if ok and lp then
            pcall(function()
                if lp.get_name then
                    name = lp:get_name()
                else
                    name = lp.Name or lp.name
                end
            end)
        end
    end

    if name then
        FALLEN_BT.local_name = tostring(name)
    end

    return FALLEN_BT.local_name
end

function FALLEN_BT_COLOR()
    return world_color_from_prefix("bullet_tracer")
end

FALLEN_BT_IMAGE = FALLEN_BT_IMAGE or {
    hitfx_spark_sheet_url = "https://fotovssylku.ru/i/roblox-10198439352-420.rgdMs",
    hitfx_smokering_sheet_url = "https://fotovssylku.ru/i/roblox-12906276200-420.rgde9",
    hitfx_particles_sheet_url = "https://fotovssylku.ru/i/roblox-14354336687-420.rgduw",
    hitfx_test1_sheet_url = "https://fotovssylku.ru/i/%D0%9C%D0%BE%D0%BD%D0%BE%D1%85%D1%80%D0%BE%D0%BC%D0%BD%D0%B0%D1%8F-%D0%B0%D0%BD%D0%B8%D0%BC%D0%B0%D1%86%D0%B8%D1%8F-%D0%BC%D0%B0%D0%B3%D0%B8%D1%87%D0%B5%D1%81%D0%BA%D0%BE%D0%B3%D0%BE-%D0%B2%D0%B7%D1%80%D1%8B%D0%B2%D0%B0-%281%29.rg4bJ",
    hitfx_test2_sheet_url = "https://fotovssylku.ru/i/%D0%90%D1%82%D0%BB%D0%B0%D1%81-%D0%BD%D0%B5%D0%BE%D0%BD%D0%BE%D0%B2%D1%8B%D1%85-%D0%BA%D0%BE%D1%81%D0%BC%D0%B8%D1%87%D0%B5%D1%81%D0%BA%D0%B8%D1%85-%D0%B2%D0%B8%D1%85%D1%80%D0%B5%D0%B9-4%C3%974.rg4YT",
    hitfx_ice_sheet_url = "https://fotovssylku.ru/i/%D0%A1%D0%BF%D1%80%D0%B0%D0%B9%D1%82-%D0%BB%D0%B8%D1%81%D1%82-%D0%BB%D0%B5%D0%B4%D1%8F%D0%BD%D0%BE%D0%B3%D0%BE-%D0%B2%D0%B7%D1%80%D1%8B%D0%B2%D0%B0.rgBs4",
    hitfx_crystal_sheet_url = "https://fotovssylku.ru/i/%D0%9A%D1%80%D0%B0%D1%81%D0%BD%D0%B0%D1%8F-%D0%B2%D0%B7%D1%80%D1%8B%D0%B2%D0%BD%D0%B0%D1%8F-%D1%8D%D0%BD%D0%B5%D1%80%D0%B3%D0%B8%D1%8F-16-%D0%BA%D0%B0%D0%B4%D1%80%D0%BE%D0%B2-VFX.rgFQA",
    bt_water_url = "https://fotovssylku.ru/i/roblox-12788927812-420-%281%29.rgxkd",
}


-- =========================================================
-- Hit Effect sprite-sheet loaders.
-- IMPORTANT: exact same PAGE -> resolve -> LoadImage -> IsImageReady
-- path used by the Aimbot tab icon. fotovssylku /i/... links are page
-- URLs, so never feed these three raw page URLs to the generic preloader.
-- =========================================================

_G.FALLEN_HITFX_SHEET_STATE =
    _G.FALLEN_HITFX_SHEET_STATE
    or {}


function FALLEN_HITFX_SHEET_GET(key, page_url)
    if type(key) ~= "string" or type(page_url) ~= "string" or page_url == "" then
        return nil
    end

    local state = _G.FALLEN_HITFX_SHEET_STATE[key]

    if type(state) ~= "table" then
        state = {
            source = nil,
            resolved = nil,
            handle = nil,
            ready = false,
            failed = false,
        }
        _G.FALLEN_HITFX_SHEET_STATE[key] = state
    end

    if state.source ~= page_url then
        state.source = page_url
        state.resolved = nil
        state.handle = nil
        state.ready = false
        state.failed = false
    end

    if state.failed == true then
        return nil
    end

    if state.ready == true and state.handle then
        return state.handle
    end

    if not state.resolved then
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end
        state.resolved = FALLEN_LOADER_RESOLVE_IMAGE_URL(page_url) or page_url
    end

    if not state.handle and type(LoadImage) == "function" then
        local ok, handle = pcall(LoadImage, state.resolved)
        if ok and handle then
            state.handle = handle
        end
    end

    local handle = state.handle
    if not handle then
        return nil
    end

    if type(IsImageFailed) == "function" then
        local ok, failed = pcall(IsImageFailed, handle)
        if ok and failed == true then
            state.failed = true
            return nil
        end
    end

    if type(IsImageReady) == "function" then
        local ok, ready = pcall(IsImageReady, handle)
        if not ok or ready ~= true then
            return nil
        end
    end

    state.ready = true
    return handle
end

function FALLEN_HITFX_SPARK_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "spark",
        FALLEN_BT_IMAGE.hitfx_spark_sheet_url
    )
end

function FALLEN_HITFX_SMOKERING_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "smokering",
        FALLEN_BT_IMAGE.hitfx_smokering_sheet_url
    )
end

function FALLEN_HITFX_PARTICLES_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "particles",
        FALLEN_BT_IMAGE.hitfx_particles_sheet_url
    )
end

function FALLEN_HITFX_TEST1_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "test1",
        FALLEN_BT_IMAGE.hitfx_test1_sheet_url
    )
end

function FALLEN_HITFX_TEST2_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "test2",
        FALLEN_BT_IMAGE.hitfx_test2_sheet_url
    )
end

function FALLEN_HITFX_ICE_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "ice",
        FALLEN_BT_IMAGE.hitfx_ice_sheet_url
    )
end

function FALLEN_HITFX_CRYSTAL_SHEET_GET()
    return FALLEN_HITFX_SHEET_GET(
        "crystal",
        FALLEN_BT_IMAGE.hitfx_crystal_sheet_url
    )
end

function FALLEN_BT_WATER_IMAGE_GET()
    return FALLEN_HITFX_SHEET_GET(
        "bt_water",
        FALLEN_BT_IMAGE.bt_water_url
    )
end


function FALLEN_BT_STYLE_INDEX()
    local style = tostring(S.bullet_tracer_style or "Neon")

    if A.bt_style_cache_name == style then
        return tonumber(A.bt_style_cache_index) or 0
    end

    if style == "Real Neon" then
        style = "Neon"
    elseif style == "Wave Lightning" then
        style = "Lightning"
    elseif style == "Gradient Laser" then
        style = "Rainbow"
    elseif style == "Solar" then
        style = "Lava"
    elseif style == "Lightning V2" or style == "Galaxy" or style == "Cosmo" then
        style = "Neon"
    elseif style ~= "Neon" and style ~= "Lightning" and style ~= "Rainbow" and style ~= "Water" and style ~= "Lava" then
        style = "Neon"
    end

    if S.bullet_tracer_style ~= style then
        S.bullet_tracer_style = style
    end

    local index = 0
    if style == "Lightning" then
        index = 1
    elseif style == "Rainbow" then
        index = 2
    elseif style == "Water" then
        index = 3
    elseif style == "Lava" then
        index = 4
    end

    A.bt_style_cache_name = style
    A.bt_style_cache_index = index
    return index
end

function FALLEN_BT_IMAGE_GET(key, url)
    if type(LoadImage) ~= "function"
        or not key
        or not url
    then
        return nil
    end

    local handle =
        FALLEN_BT_IMAGE[key]

    -- Reuse the sequential startup preload exactly like the other URL images.
    -- This avoids a second LoadImage request the first time Galaxy is drawn.
    if not handle
        and type(_G.FALLEN_IMAGE_PRELOAD_HANDLES) == "table"
    then
        local preloaded =
            _G.FALLEN_IMAGE_PRELOAD_HANDLES[url]

        if preloaded then
            FALLEN_BT_IMAGE[key] = preloaded
            handle = preloaded
        end
    end

    if not handle then
        local ok, loaded =
            pcall(
                LoadImage,
                url
            )

        if ok and loaded then
            FALLEN_BT_IMAGE[key] = loaded
            handle = loaded
        end
    end

    if not handle then
        return nil
    end

    if type(IsImageFailed) == "function" then
        local ok, failed =
            pcall(
                IsImageFailed,
                handle
            )

        if ok and failed == true then
            FALLEN_BT_IMAGE[key] = nil
            return nil
        end
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if ok and ready == true then
            return handle
        end

        return nil
    end

    return handle
end

-- Galaxy URL fallback for hosts where Drawing.LoadImage cannot consume the
-- fotovssylku page/redirect directly.  We fetch it once in the startup worker,
-- extract the actual image URL when needed, save the binary body locally, then
-- let stb_image load the local file.  Never call this from on_render.
-- Diagnostic preview requested by the user.
-- It is intentionally drawn next to the menu so we can tell immediately
-- whether the URL resolved/decoded independently from tracer logic.
function FALLEN_BT_WEAPON_READY()
    if type(FALLEN_LOCAL_HOLDING_GUN) == "function" then
        return FALLEN_LOCAL_HOLDING_GUN() == true
    end

    if type(fap_detect_weapon) == "function" then
        local ok, weapon = pcall(fap_detect_weapon)
        return ok and weapon ~= nil and tostring(weapon) ~= ""
    end

    return false
end

function FALLEN_BT_VFX_ROOT()
    local now = tick()

    if FALLEN_BT.vfx_root
        and FALLEN_BT_VFX_INSTANCE_VALID(FALLEN_BT.vfx_root)
        and now - (tonumber(FALLEN_BT.vfx_root_last) or 0) < 1.0
    then
        return FALLEN_BT.vfx_root
    end

    FALLEN_BT.vfx_root_last = now
    FALLEN_BT.vfx_root = nil

    if not rbx
        or type(rbx.workspace) ~= "function"
    then
        return nil
    end

    local workspace = nil

    pcall(function()
        workspace = rbx.workspace()
    end)

    if not workspace then
        return nil
    end

    local vfx = nil

    pcall(function()
        vfx = workspace:find_first_child("VFX") or workspace:find_first_child("Effects")
    end)

    if not vfx then
        return nil
    end

    FALLEN_BT.vfx_root = vfx
    return vfx
end

function FALLEN_BT_VFX_INSTANCE_VALID(
    inst
)
    if not inst then
        return false
    end

    local valid =
        true

    pcall(function()
        if type(inst.is_valid) == "function" then
            valid =
                inst:is_valid()
                == true
        end
    end)

    return
        valid == true
end


FALLEN_VFX_SCAN_SHARED =
    FALLEN_VFX_SCAN_SHARED
    or {
        time = 0,
        snapshot = nil,
        queue = {},
        queue_used = 0,
        generation = 0,
        mode = nil,
    }

function FALLEN_VFX_SAFE_CHILDREN(inst)
    return inst:get_children()
end

function FALLEN_VFX_SAFE_NAME(inst)
    return inst:get_name()
end

function FALLEN_BT_VFX_SCAN(
    min_interval,
    need_holes
)
    local now = tick()
    local shared = FALLEN_VFX_SCAN_SHARED

    min_interval =
        clamp(
            tonumber(min_interval)
            or 0.040,
            0.015,
            0.50
        )

    local wanted_mode =
        need_holes == false
        and "blood"
        or "full"

    -- A "full" snapshot is also valid for BloodPart-only consumers.
    local cached_mode_ok =
        shared.mode == "full"
        or shared.mode == wanted_mode

    if type(shared.snapshot) == "table"
        and cached_mode_ok
        and now - (tonumber(shared.time) or 0) < min_interval
    then
        return
            shared.snapshot,
            tonumber(shared.generation) or 0,
            false
    end

    local root =
        FALLEN_BT_VFX_ROOT()

    if not root then
        shared.snapshot = {}
        shared.time = now
        shared.mode = wanted_mode
        shared.generation =
            (tonumber(shared.generation) or 0)
            + 1

        return
            shared.snapshot,
            shared.generation,
            true
    end

    local out = {}
    local visited = 0
    local ok_root, children = pcall(FALLEN_VFX_SAFE_CHILDREN, root)

    if ok_root and type(children) == "table" then
        -- Scan newest direct children of Workspace/VFX backwards first (max 180) so we never freeze on giant historical VFX counts.
        local start_i = #children
        local stop_i = math.max(1, start_i - 179)

        for i = start_i, stop_i, -1 do
            if visited >= 220 then break end
            local inst = children[i]
            if inst then
                visited = visited + 1
                local ok_n, raw_name = pcall(FALLEN_VFX_SAFE_NAME, inst)
                local name = string.lower(tostring((ok_n and raw_name) or ""))

                if name == "vms"
                    or name == "viewmodel"
                    or name == "viewmodels"
                    or name == "camera"
                then
                    -- Never traverse first-person viewmodel rigs inside VFX.
                else
                    local is_blood =
                        name == "bloodpart"
                        or string.find(name, "blood", 1, true) ~= nil

                    local is_hole =
                        name == "hole"
                        or name == "metalhole"
                        or string.sub(name, -4) == "hole"
                        or string.find(name, "bullethole", 1, true) ~= nil
                        or string.find(name, "impact", 1, true) ~= nil

                    if is_blood or (wanted_mode == "full" and is_hole) then
                        local addr = inst.addr
                        if addr and addr ~= 0 then
                            out[tostring(addr)] = inst
                        end
                    elseif name == "holes"
                        or name == "blood"
                        or name == "impacts"
                        or name == "folder"
                    then
                        -- Inspect only impact container subfolders, newest entries first.
                        local ok_sub, sub = pcall(FALLEN_VFX_SAFE_CHILDREN, inst)
                        if ok_sub and type(sub) == "table" then
                            local s_start = #sub
                            local s_stop = math.max(1, s_start - 59)
                            for j = s_start, s_stop, -1 do
                                if visited >= 220 then break end
                                visited = visited + 1
                                local ch = sub[j]
                                if ch then
                                    local ok_cn, raw_cn = pcall(FALLEN_VFX_SAFE_NAME, ch)
                                    local cn = string.lower(tostring((ok_cn and raw_cn) or ""))
                                    local cb = cn == "bloodpart" or string.find(cn, "blood", 1, true) ~= nil
                                    local ch_hole = cn == "hole" or cn == "metalhole" or string.sub(cn, -4) == "hole" or string.find(cn, "bullethole", 1, true) ~= nil or string.find(cn, "impact", 1, true) ~= nil
                                    if cb or (wanted_mode == "full" and ch_hole) then
                                        local caddr = ch.addr
                                        if caddr and caddr ~= 0 then
                                            out[tostring(caddr)] = ch
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    shared.queue_used = 0
    shared.snapshot = out
    shared.time = now
    shared.mode = wanted_mode
    shared.generation =
        (tonumber(shared.generation) or 0)
        + 1

    return
        out,
        shared.generation,
        true
end

function FALLEN_BT_VFX_IS_IMPACT_NAME(
    inst
)
    if not FALLEN_BT_VFX_INSTANCE_VALID(
        inst
    )
    then
        return false
    end

    local name = nil

    pcall(function()
        name =
            inst:get_name()
    end)

    name =
        string.lower(
            tostring(
                name or ""
            )
        )

    return
        name == "hole"
        or name == "metalhole"
        or string.sub(name, -4) == "hole"
        or string.find(name, "bullethole", 1, true) ~= nil
        or string.find(name, "impact", 1, true) ~= nil
        or name == "bloodpart"
        or string.find(name, "blood", 1, true) ~= nil
        or name == "casinglarge"
        or name == "casingsmall"
end


function FALLEN_BT_VFX_POSITION(
    inst
)
    if not FALLEN_BT_VFX_IS_IMPACT_NAME(
        inst
    )
    then
        return nil
    end

    local impact_name = nil

    pcall(function()
        impact_name =
            string.lower(
                tostring(
                    inst:get_name()
                    or ""
                )
            )
    end)

    -- CasingLarge / CasingSmall are only container Models.
    -- Their actual positional MeshPart is:
    -- CasingLarge -> Main
    -- CasingSmall -> Main
    if impact_name == "casinglarge"
        or impact_name == "casingsmall"
    then
        local main = nil

        pcall(function()
            main =
                inst:find_first_child(
                    "Main"
                )
        end)

        if main
            and FALLEN_BT_VFX_INSTANCE_VALID(
                main
            )
        then
            local class_name = nil

            pcall(function()
                class_name =
                    main:get_class()
            end)

            if class_name == "MeshPart"
                or class_name == "Part"
                or class_name == "UnionOperation"
                or class_name == "BasePart"
            then
                local main_pos = nil

                pcall(function()
                    main_pos =
                        main:get_position()
                end)

                if main_pos
                    and main_pos.X ~= nil
                    and main_pos.Y ~= nil
                    and main_pos.Z ~= nil
                then
                    return {
                        X = main_pos.X,
                        Y = main_pos.Y,
                        Z = main_pos.Z,
                    }
                end
            end
        end

        -- Do not fall back to the Model or some unrelated child.
        return nil
    end

    -- Hole / MetalHole / BloodPart:
    -- first use the object itself if it has a world position.
    local pos = nil

    pcall(function()
        pos =
            inst:get_position()
    end)

    if pos
        and pos.X ~= nil
        and pos.Y ~= nil
        and pos.Z ~= nil
    then
        return {
            X = pos.X,
            Y = pos.Y,
            Z = pos.Z,
        }
    end

    -- If one of those is a Model/Folder, keep the old direct-child fallback.
    local children = nil

    pcall(function()
        children =
            inst:get_children()
    end)

    if type(children) == "table" then
        for _, child in ipairs(children) do
            if FALLEN_BT_VFX_INSTANCE_VALID(
                child
            )
            then
                local class_name = nil

                pcall(function()
                    class_name =
                        child:get_class()
                end)

                if class_name == "MeshPart"
                    or class_name == "Part"
                    or class_name == "UnionOperation"
                    or class_name == "BasePart"
                then
                    local child_pos = nil

                    pcall(function()
                        child_pos =
                            child:get_position()
                    end)

                    if child_pos
                        and child_pos.X ~= nil
                        and child_pos.Y ~= nil
                        and child_pos.Z ~= nil
                    then
                        return {
                            X = child_pos.X,
                            Y = child_pos.Y,
                            Z = child_pos.Z,
                        }
                    end
                end
            end
        end
    end

    return nil
end


function FALLEN_BT_ORIGIN()
    local cam_pos, cam_rot = nil, nil
    pcall(function()
        if aim and type(aim.get_camera_position) == "function" then
            cam_pos = aim.get_camera_position()
        end
        if aim and type(aim.get_camera_rotation) == "function" then
            cam_rot = aim.get_camera_rotation()
        end
    end)

    local head_pos = nil
    pcall(function()
        if rbx and type(rbx.local_head) == "function" then
            local head = rbx.local_head()
            if head and (type(head.is_valid) ~= "function" or head:is_valid() == true) then
                head_pos = head:get_position()
            end
        end
    end)

    local use_fp_muzzle = false
    if cam_pos and cam_pos.X ~= nil and type(cam_rot) == "table" and #cam_rot >= 9 then
        if not head_pos or head_pos.X == nil then
            use_fp_muzzle = true
        else
            local dx = (tonumber(head_pos.X) or 0) - (tonumber(cam_pos.X) or 0)
            local dy = (tonumber(head_pos.Y) or 0) - (tonumber(cam_pos.Y) or 0)
            local dz = (tonumber(head_pos.Z) or 0) - (tonumber(cam_pos.Z) or 0)
            if (dx * dx + dy * dy + dz * dz) < 7.8 then
                use_fp_muzzle = true
            end
        end
    end

    if use_fp_muzzle then
        local fx = -(tonumber(cam_rot[3]) or 0)
        local fy = -(tonumber(cam_rot[6]) or 0)
        local fz = -(tonumber(cam_rot[9]) or 1)
        local rx = tonumber(cam_rot[1]) or 1
        local ry = tonumber(cam_rot[4]) or 0
        local rz = tonumber(cam_rot[7]) or 0
        local ux = tonumber(cam_rot[2]) or 0
        local uy = tonumber(cam_rot[5]) or 1
        local uz = tonumber(cam_rot[8]) or 0
        return {
            X = cam_pos.X + fx * 1.4 - ux * 0.25 + rx * 0.25,
            Y = cam_pos.Y + fy * 1.4 - uy * 0.25 + ry * 0.25,
            Z = cam_pos.Z + fz * 1.4 - uz * 0.25 + rz * 0.25,
        }
    end

    if head_pos and head_pos.X ~= nil and head_pos.Y ~= nil and head_pos.Z ~= nil then
        return {
            X = head_pos.X,
            Y = head_pos.Y,
            Z = head_pos.Z,
        }
    end

    if cam_pos and cam_pos.X ~= nil and cam_pos.Y ~= nil and cam_pos.Z ~= nil then
        return {
            X = cam_pos.X,
            Y = cam_pos.Y,
            Z = cam_pos.Z,
        }
    end

    return nil
end


function FALLEN_BT_FOV_RADIUS()
    local base = key_down(0x02) == true and 110 or 150
    if S.silent_enabled == true then
        return math.max(base, (tonumber(S.silent_fov) or 180) + 45)
    end
    return base
end


function FALLEN_BT_FOV_CENTER()
    local cx, cy = nil, nil

    if type(crosshair_pos) == "function" then
        pcall(function()
            local c = crosshair_pos()

            if c then
                cx = tonumber(c.X or c.x or c[1])
                cy = tonumber(c.Y or c.y or c[2])
            end
        end)
    end

    if (cx == nil or cy == nil)
        and type(FALLEN_CUSTOM_FOV_CENTER) == "function"
    then
        pcall(function()
            cx, cy = FALLEN_CUSTOM_FOV_CENTER()
        end)
    end

    return tonumber(cx), tonumber(cy)
end


-- Capture the exact view used for the hidden Bullet Tracer FOV check.
-- We keep camera basis + viewport + crosshair position from the shot moment,
-- then project future Hole/BloodPart positions through this SAVED view.
function FALLEN_BT_CAPTURE_SHOT_VIEW(force)
    local now = tick()

    if force ~= true
        and now - (tonumber(FALLEN_BT.vfx_shot_view_last) or 0) < 0.040
    then
        return
    end

    FALLEN_BT.vfx_shot_view_last = now

    local cam = nil
    local cam_pos = nil
    local rot = nil
    local fov = nil

    if rbx and type(rbx.camera) == "function" then
        pcall(function() cam = rbx.camera() end)
        if cam then
            pcall(function() cam_pos = cam:camera_pos() end)
            pcall(function() rot = cam:camera_rotation() end)
            pcall(function() fov = cam:camera_fov() end)
        end
    end

    if (not cam_pos or cam_pos.X == nil) and aim and type(aim.get_camera_position) == "function" then
        pcall(function() cam_pos = aim.get_camera_position() end)
    end
    if (type(rot) ~= "table" or #rot < 9) and aim and type(aim.get_camera_rotation) == "function" then
        pcall(function() rot = aim.get_camera_rotation() end)
    end
    if fov == nil and aim and type(aim.get_camera_fov) == "function" then
        pcall(function() fov = aim.get_camera_fov() end)
    end

    if not cam_pos
        or type(rot) ~= "table"
        or #rot < 9
    then
        return
    end

    local dims = nil

    if type(ScreenSize) == "function" then
        pcall(function()
            dims = ScreenSize()
        end)
    end

    if type(dims) ~= "table" then
        return
    end

    local vw = tonumber(dims.Width or dims.width or dims.X or dims.x)
    local vh = tonumber(dims.Height or dims.height or dims.Y or dims.y)

    if not vw or not vh or vw <= 0 or vh <= 0 then
        return
    end

    local cx, cy = FALLEN_BT_FOV_CENTER()

    if not cx or not cy then
        cx = vw * 0.5
        cy = vh * 0.5
    end

    fov = tonumber(fov) or math.rad(70)

    -- Custom camera API exposes FOV in radians. Keep a defensive degrees
    -- fallback for older builds that may return a degree value.
    if fov > math.pi * 1.25 then
        fov = math.rad(fov)
    end

    fov = clamp(fov, math.rad(20), math.rad(150))

    local snapshot = {
        time = now,
        px = tonumber(cam_pos.X),
        py = tonumber(cam_pos.Y),
        pz = tonumber(cam_pos.Z),

        -- Rotation matrix columns are the camera world-space local axes.
        -- Local -Z is camera forward.
        rx = tonumber(rot[1]),
        ry = tonumber(rot[4]),
        rz = tonumber(rot[7]),

        ux = tonumber(rot[2]),
        uy = tonumber(rot[5]),
        uz = tonumber(rot[8]),

        fx = -tonumber(rot[3]),
        fy = -tonumber(rot[6]),
        fz = -tonumber(rot[9]),

        vw = vw,
        vh = vh,
        cx = tonumber(cx),
        cy = tonumber(cy),
        fov = fov,
        radius = FALLEN_BT_FOV_RADIUS(),
    }

    for _, key in ipairs({
        "px", "py", "pz",
        "rx", "ry", "rz",
        "ux", "uy", "uz",
        "fx", "fy", "fz",
        "vw", "vh", "cx", "cy", "fov", "radius",
    }) do
        if snapshot[key] == nil then
            return
        end
    end

    local list = FALLEN_BT.vfx_shot_views
    list[#list + 1] = snapshot

    -- One second is the longest accepted BloodPart impact window.
    for i = #list, 1, -1 do
        if now - (tonumber(list[i].time) or 0) > 1.05 then
            table.remove(list, i)
        end
    end

    while #list > 32 do
        table.remove(list, 1)
    end
end


function FALLEN_BT_FOV_CHECK_SNAPSHOT(pos, snapshot)
    if not pos or type(snapshot) ~= "table" then
        return false, nil
    end

    local dx = tonumber(pos.X) - tonumber(snapshot.px)
    local dy = tonumber(pos.Y) - tonumber(snapshot.py)
    local dz = tonumber(pos.Z) - tonumber(snapshot.pz)

    if not dx or not dy or not dz then
        return false, nil
    end

    local local_x =
        dx * snapshot.rx
        + dy * snapshot.ry
        + dz * snapshot.rz

    local local_y =
        dx * snapshot.ux
        + dy * snapshot.uy
        + dz * snapshot.uz

    local local_z =
        dx * snapshot.fx
        + dy * snapshot.fy
        + dz * snapshot.fz

    -- Behind the saved camera view cannot be inside its FOV.
    if local_z <= 0.001 then
        return false, nil
    end

    local focal =
        snapshot.vh
        / (2 * math.tan(snapshot.fov * 0.5))

    if focal <= 0 then
        return false, nil
    end

    local sx =
        snapshot.vw * 0.5
        + (local_x / local_z) * focal

    local sy =
        snapshot.vh * 0.5
        - (local_y / local_z) * focal

    local ddx = sx - snapshot.cx
    local ddy = sy - snapshot.cy
    local dist_sq = ddx * ddx + ddy * ddy
    local radius = tonumber(snapshot.radius) or 40

    return dist_sq <= radius * radius, dist_sq
end


function FALLEN_BT_FOV_CHECK_SHOT_VIEWS(pos, max_age)
    local list = FALLEN_BT.vfx_shot_views

    if type(list) ~= "table" or #list == 0 then
        return false, nil
    end

    local now = tick()
    local age_limit = tonumber(max_age) or 1.00
    local best_dist_sq = nil

    for i = #list, 1, -1 do
        local snapshot = list[i]
        local age = now - (tonumber(snapshot.time) or 0)

        if age <= age_limit then
            local ok, dist_sq =
                FALLEN_BT_FOV_CHECK_SNAPSHOT(
                    pos,
                    snapshot
                )

            if ok then
                return true, dist_sq
            end

            if dist_sq ~= nil
                and (
                    best_dist_sq == nil
                    or dist_sq < best_dist_sq
                )
            then
                best_dist_sq = dist_sq
            end
        end
    end

    return false, best_dist_sq
end


function FALLEN_BT_VFX_KIND(inst)
    if not inst
        or not FALLEN_BT_VFX_INSTANCE_VALID(inst)
    then
        return nil
    end

    local name = nil

    pcall(function()
        name = inst:get_name()
    end)

    name = string.lower(tostring(name or ""))

    if name == "casinglarge"
        or name == "casingsmall"
    then
        return "casing"
    end

    if name == "bloodpart"
        or string.find(name, "blood", 1, true) ~= nil
    then
        return "bloodpart"
    end

    if name == "hole"
        or name == "metalhole"
        or string.sub(name, -4) == "hole"
        or string.find(name, "bullethole", 1, true) ~= nil
        or string.find(name, "impact", 1, true) ~= nil
    then
        return "hole"
    end

    return nil
end


function FALLEN_BT_VFX_FIND_NEW_IMPACT(
    previous,
    current,
    origin,
    shot_age
)
    if type(current) ~= "table"
        or not origin
    then
        return nil
    end

    previous =
        type(previous) == "table"
        and previous
        or {}

    shot_age = tonumber(shot_age) or 999

    local best_pos = nil
    local best_world_dist_sq = nil
    local best_fov_dist_sq = nil
    local best_priority = -1

    -- Keep the hidden FOV validation, but validate each new impact against
    -- camera/crosshair snapshots SAVED during the shot. Recoil may move the
    -- live camera immediately afterwards; it no longer moves this check.
    for key, inst in pairs(current) do
        if previous[key] == nil then
            local kind =
                FALLEN_BT_VFX_KIND(inst)

            local allowed = false
            local priority = 0
            local max_fov_age = 0

            if kind == "bloodpart" then
                allowed = shot_age <= 1.00
                priority = 2
                max_fov_age = 1.00

            elseif kind == "hole" then
                allowed = shot_age <= 0.70
                priority = 1
                max_fov_age = 0.70
            end

            -- Casings stay excluded: they are not bullet impact endpoints.
            if allowed then
                local pos =
                    FALLEN_BT_VFX_POSITION(inst)

                if pos then
                    local in_shot_fov, fov_dist_sq =
                        FALLEN_BT_FOV_CHECK_SHOT_VIEWS(
                            pos,
                            max_fov_age
                        )

                    if in_shot_fov then
                        local dx = tonumber(pos.X) - tonumber(origin.X)
                        local dy = tonumber(pos.Y) - tonumber(origin.Y)
                        local dz = tonumber(pos.Z) - tonumber(origin.Z)
                        local world_dist_sq =
                            dx * dx + dy * dy + dz * dz

                        if world_dist_sq >= 1 then
                            local better = false

                            if priority > best_priority then
                                better = true
                            elseif priority == best_priority then
                                if best_fov_dist_sq == nil
                                    or (
                                        fov_dist_sq ~= nil
                                        and fov_dist_sq < best_fov_dist_sq
                                    )
                                then
                                    better = true
                                elseif fov_dist_sq == best_fov_dist_sq
                                    and (
                                        best_world_dist_sq == nil
                                        or world_dist_sq < best_world_dist_sq
                                    )
                                then
                                    better = true
                                end
                            end

                            if better then
                                best_priority = priority
                                best_fov_dist_sq = fov_dist_sq
                                best_world_dist_sq = world_dist_sq

                                best_pos = {
                                    X = pos.X,
                                    Y = pos.Y,
                                    Z = pos.Z,

                                    auto_prediction = false,
                                    prediction_time = 0,
                                    gravity = 0,
                                    bullet_speed = 0,
                                    source = "vfx_impact_saved_shot_fov",
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    return best_pos
end


function FALLEN_BT_ADD(origin, target)
    if not origin or not target then
        return
    end

    FALLEN_BT.items[#FALLEN_BT.items + 1] = {
        ox = origin.X,
        oy = origin.Y,
        oz = origin.Z,

        tx = target.X,
        ty = target.Y,
        tz = target.Z,

        auto_prediction =
            target.auto_prediction == true,

        prediction_time =
            tonumber(target.prediction_time)
            or 0,

        gravity =
            tonumber(target.gravity)
            or 0,

        bullet_speed =
            tonumber(target.bullet_speed)
            or 0,

        created = tick(),
        owner = FALLEN_BT_LOCAL_NAME(),

        seed =
            (#FALLEN_BT.items + 1) * 19
            + math.floor(tick() * 1000),

        hue =
            (
                (tonumber(S.bullet_tracer_h) or 0.58)
                + (#FALLEN_BT.items + 1) * 0.173
            ) % 1,
    }

    while #FALLEN_BT.items > 16 do
        table.remove(FALLEN_BT.items, 1)
    end
end

function FALLEN_BT_PROJECT(pos)
    if not aim
        or type(aim.world_to_screen) ~= "function"
        or not pos
    then
        return nil
    end

    local ok, s = pcall(aim.world_to_screen, pos)
    if ok and s and s.visible then
        return s
    end

    return nil
end


function FALLEN_PLAYER_HIT_POLL(now, active_shot, origin)
    if not players or type(players.get_all) ~= "function" then
        return
    end

    if active_shot then
        if now - (tonumber(A.hit_poll_active_t) or 0) < 0.008 then
            return
        end
        A.hit_poll_active_t = now
    else
        if now - (tonumber(A.hit_poll_idle_t) or 0) < 0.18 then
            return
        end
    end
    A.hit_poll_idle_t = now

    local ok, list = pcall(players.get_all)
    if not ok or type(list) ~= "table" then
        return
    end

    A.hit_hp_map = A.hit_hp_map or {}
    local hp_map = A.hit_hp_map
    local gun_held = false
    local cx, cy = nil, nil
    local max_r_sq = 0

    if active_shot then
        gun_held = type(FALLEN_LOCAL_HOLDING_GUN) ~= "function" or FALLEN_LOCAL_HOLDING_GUN() == true
        cx, cy = FALLEN_HITFX_FOV_CENTER()
        local max_r = (S.silent_enabled == true) and math.max(180, (tonumber(S.silent_fov) or 180) + 60) or 220
        max_r_sq = max_r * max_r
    end

    local best_hit = nil
    local best_dist_sq = nil

    for i = 1, #list do
        local p = list[i]
        if p and not p.is_self and p.health ~= nil then
            local k = p.address or p.player_addr or p.character_addr or p.name
            if k and k ~= "" then
                local cur_hp = tonumber(p.health) or 0
                local prev_hp = hp_map[k]
                hp_map[k] = cur_hp

                if active_shot
                    and gun_held
                    and prev_hp ~= nil
                    and prev_hp - cur_hp >= 0.2
                    and cur_hp >= 0
                then
                    local candidate_pos = p.head_pos or p.position
                    local best_p_dsq = nil
                    local hp_pos = p.head_pos
                    if hp_pos and hp_pos.X ~= nil and hp_pos.Y ~= nil and hp_pos.Z ~= nil then
                        local scr = FALLEN_BT_PROJECT(hp_pos)
                        if scr and scr.X and scr.Y and cx and cy then
                            local dx = scr.X - cx
                            local dy = scr.Y - cy
                            local dsq = dx * dx + dy * dy
                            if dsq <= max_r_sq then
                                best_p_dsq = dsq
                                candidate_pos = hp_pos
                            end
                        end
                    end
                    local body_pos = p.position
                    if body_pos and body_pos.X ~= nil and body_pos.Y ~= nil and body_pos.Z ~= nil then
                        local scr = FALLEN_BT_PROJECT(body_pos)
                        if scr and scr.X and scr.Y and cx and cy then
                            local dx = scr.X - cx
                            local dy = scr.Y - cy
                            local dsq = dx * dx + dy * dy
                            if dsq <= max_r_sq and (best_p_dsq == nil or dsq < best_p_dsq) then
                                best_p_dsq = dsq
                                candidate_pos = body_pos
                            end
                        end
                    end
                    if best_p_dsq ~= nil and (best_dist_sq == nil or best_p_dsq < best_dist_sq) then
                        best_dist_sq = best_p_dsq
                        best_hit = { X = candidate_pos.X, Y = candidate_pos.Y, Z = candidate_pos.Z }
                    end
                end
            end
        end
    end

    if best_hit then
        if S.hit_effect_enabled == true and (now - (tonumber(A.last_hitfx_spawn) or 0)) > 0.05 then
            FALLEN_HITFX_ADD(best_hit)
            A.last_hitfx_spawn = now
        end
        if S.bullet_tracer_enabled == true and origin and (now - (tonumber(A.last_bt_spawn) or 0)) > 0.04 then
            FALLEN_BT_ADD(origin, best_hit)
            A.last_bt_spawn = now
            FALLEN_BT.pending_ray_at = nil
        end
    end
end

function FALLEN_BT_SHOT_TICK()
    local enabled =
        S.bullet_tracer_enabled == true
        and FALLEN_BT_WEAPON_READY()

    if not enabled then
        if FALLEN_BT.vfx_runtime_active == true then
            FALLEN_BT.vfx_seen = {}
            FALLEN_BT.vfx_seen_init = false
            FALLEN_BT.vfx_prev_lmb = false
            FALLEN_BT.vfx_watch_until = 0
            FALLEN_BT.vfx_shot_time = nil
            FALLEN_BT.vfx_shot_views = {}
            FALLEN_BT.vfx_shot_view_last = 0
            FALLEN_BT.vfx_idle_scan_last = 0
            FALLEN_BT.vfx_scan_generation = nil
            FALLEN_BT.pending_ray_at = nil
        end

        FALLEN_BT.vfx_runtime_active = false
        return
    end

    FALLEN_BT.vfx_runtime_active = true

    local now = tick()
    local lmb =
        (S.visible ~= true)
        and key_down(VK_LBUTTON) == true

    local watch_until =
        tonumber(
            FALLEN_BT.vfx_watch_until
        )
        or 0

    if not lmb
        and now >= watch_until
    then
        FALLEN_PLAYER_HIT_POLL(now, false, nil)
        if now
            - (
                tonumber(
                    FALLEN_BT.vfx_idle_scan_last
                )
                or 0
            )
            >= 0.50
        then
            local current, generation =
                FALLEN_BT_VFX_SCAN(
                    0.50,
                    true
                )

            FALLEN_BT.vfx_seen = current
            FALLEN_BT.vfx_seen_init = true
            FALLEN_BT.vfx_scan_generation = generation
            FALLEN_BT.vfx_idle_scan_last = now
        end

        FALLEN_BT.vfx_prev_lmb = false
        FALLEN_BT.vfx_shot_time = nil
        FALLEN_BT.pending_ray_at = nil

        if #FALLEN_BT.vfx_shot_views > 0 then
            FALLEN_BT.vfx_shot_views = {}
        end

        FALLEN_BT.vfx_shot_view_last = 0
        return
    end

    if lmb
        and FALLEN_BT.vfx_prev_lmb ~= true
    then
        if FALLEN_BT.vfx_seen_init ~= true then
            local init_snap, init_gen = FALLEN_BT_VFX_SCAN(0.015, true)
            FALLEN_BT.vfx_seen = init_snap or {}
            FALLEN_BT.vfx_seen_init = true
            FALLEN_BT.vfx_scan_generation = init_gen
        end
        FALLEN_BT.vfx_shot_time = now
        FALLEN_BT.vfx_watch_until = now + 1.00
        FALLEN_BT.pending_ray_at = now + 0.085
        FALLEN_BT_CAPTURE_SHOT_VIEW(true)

    elseif lmb then
        FALLEN_BT.vfx_shot_time = now
        FALLEN_BT.vfx_watch_until = now + 1.00
        if not FALLEN_BT.pending_ray_at and (now - (tonumber(A.last_bt_spawn) or 0)) >= 0.12 then
            FALLEN_BT.pending_ray_at = now + 0.085
        end
        FALLEN_BT_CAPTURE_SHOT_VIEW(false)
    end

    FALLEN_BT.vfx_prev_lmb = lmb

    local origin = FALLEN_BT_ORIGIN()
    FALLEN_PLAYER_HIT_POLL(now, true, origin)

    -- Heavy Workspace/VFX traversal is capped at 25 Hz during fire.
    -- The shared generation lets Tracer + HitFX consume the same scan once.
    local current, generation =
        FALLEN_BT_VFX_SCAN(
            0.040,
            true
        )

    local impact = nil
    if generation ~= nil
        and generation ~= FALLEN_BT.vfx_scan_generation
    then
        local previous = FALLEN_BT.vfx_seen or {}
        FALLEN_BT.vfx_scan_generation = generation
        FALLEN_BT.vfx_seen = current

        if origin then
            local shot_age = now - (tonumber(FALLEN_BT.vfx_shot_time) or now)
            impact = FALLEN_BT_VFX_FIND_NEW_IMPACT(previous, current, origin, shot_age)
        end
    end

    if impact and origin then
        FALLEN_BT_ADD(origin, impact)
        A.last_bt_spawn = now
        FALLEN_BT.pending_ray_at = nil
    elseif FALLEN_BT.pending_ray_at
        and now >= FALLEN_BT.pending_ray_at
        and (now - (tonumber(A.last_bt_spawn) or 0)) >= 0.08
        and origin
        and (type(FALLEN_LOCAL_HOLDING_GUN) ~= "function" or FALLEN_LOCAL_HOLDING_GUN() == true)
    then
        -- Fallback shot ray along crosshair when no Workspace/VFX hole or HP drop fired within 85ms.
        FALLEN_BT.pending_ray_at = nil
        local cam_pos, cam_rot = nil, nil
        pcall(function()
            if aim and aim.get_camera_position then cam_pos = aim.get_camera_position() end
            if aim and aim.get_camera_rotation then cam_rot = aim.get_camera_rotation() end
        end)
        if cam_pos and cam_pos.X ~= nil and type(cam_rot) == "table" and #cam_rot >= 9 then
            local fx = -(tonumber(cam_rot[3]) or 0)
            local fy = -(tonumber(cam_rot[6]) or 0)
            local fz = -(tonumber(cam_rot[9]) or 1)
            FALLEN_BT_ADD(origin, {
                X = cam_pos.X + fx * 180,
                Y = cam_pos.Y + fy * 180,
                Z = cam_pos.Z + fz * 180,
                auto_prediction = false,
            })
            A.last_bt_spawn = now
        end
    end
end

function FALLEN_BT_REVEALED_POINTS(points, reveal, out)
    out = out or {}
    local old_count = #out
    local count = 0

    if type(points) ~= "table" or #points == 0 then
        for i = 1, old_count do out[i] = nil end
        return out
    end

    local max_u = clamp(tonumber(reveal) or 0, 0, 1)
    local first = points[1]

    if not first then
        for i = 1, old_count do out[i] = nil end
        return out
    end

    count = 1
    local dst = out[1] or {}
    out[1] = dst
    dst.x = first.x
    dst.y = first.y
    dst.u = tonumber(first.u) or 0
    dst.wx = first.wx
    dst.wy = first.wy
    dst.wz = first.wz

    if max_u > dst.u then
        local prev = first
        for i = 2, #points do
            local cur = points[i]
            if cur and prev and cur.x and cur.y and prev.x and prev.y then
                local pu = tonumber(prev.u) or 0
                local cu = tonumber(cur.u) or pu

                if cu <= max_u + 0.000001 then
                    count = count + 1
                    local o = out[count] or {}
                    out[count] = o
                    o.x, o.y, o.u = cur.x, cur.y, cu
                    o.wx, o.wy, o.wz = cur.wx, cur.wy, cur.wz
                    prev = cur
                else
                    local span = cu - pu
                    if span > 0.000001 and max_u > pu then
                        local t = clamp((max_u - pu) / span, 0, 1)
                        count = count + 1
                        local o = out[count] or {}
                        out[count] = o
                        o.x = prev.x + (cur.x - prev.x) * t
                        o.y = prev.y + (cur.y - prev.y) * t
                        o.u = max_u

                        if prev.wx ~= nil and prev.wy ~= nil and prev.wz ~= nil and cur.wx ~= nil and cur.wy ~= nil and cur.wz ~= nil then
                            o.wx = prev.wx + (cur.wx - prev.wx) * t
                            o.wy = prev.wy + (cur.wy - prev.wy) * t
                            o.wz = prev.wz + (cur.wz - prev.wz) * t
                        else
                            o.wx, o.wy, o.wz = nil, nil, nil
                        end
                    end
                    break
                end
            end
        end
    end

    for i = count + 1, old_count do out[i] = nil end
    return out
end

function FALLEN_BT_COLLINEAR_BANDS(points, band_count, out)
    out = out or {}
    local old_count = #out
    if type(points) ~= "table" or #points < 2 then
        for i = 1, old_count do out[i] = nil end
        return out
    end
    if #points > 2 or (band_count or 1) <= 1 then
        for i = 1, #points do
            local p = points[i]
            local o = out[i] or {}
            out[i] = o
            o.x, o.y, o.u = p.x, p.y, p.u
        end
        for i = #points + 1, old_count do out[i] = nil end
        return out
    end
    local p0 = points[1]
    local p1 = points[2]
    local n = math.max(1, math.floor(band_count))
    local u0 = tonumber(p0.u) or 0
    local u1 = tonumber(p1.u) or 1
    for i = 0, n do
        local t = i / n
        local o = out[i + 1] or {}
        out[i + 1] = o
        o.x = p0.x + (p1.x - p0.x) * t
        o.y = p0.y + (p1.y - p0.y) * t
        o.u = u0 + (u1 - u0) * t
    end
    for i = n + 2, old_count do out[i] = nil end
    return out
end

function FALLEN_BT_DRAW_WATER(
    tr,
    points,
    reveal,
    alpha,
    thick
)
    if type(points) ~= "table"
        or #points < 2
        or type(DrawLine) ~= "function"
    then
        return
    end

    local max_u = clamp(tonumber(reveal) or 0, 0, 1)
    if max_u <= 0.001 then
        return
    end

    tr._revealed_points = tr._revealed_points or {}
    local visible_points = FALLEN_BT_REVEALED_POINTS(points, max_u, tr._revealed_points)
    if #visible_points < 2 then
        return
    end

    tr._band_points = tr._band_points or {}
    local band_points = FALLEN_BT_COLLINEAR_BANDS(visible_points, 6, tr._band_points)
    if #band_points < 2 then
        return
    end

    local col = FALLEN_BT_COLOR()
    local beam_w = clamp((tonumber(thick) or 2) * 1.45, 2.2, 9.5)
    local p_start = band_points[1]
    local p_end = band_points[#band_points]

    -- Continuous crisp outer rim (zero joint overlaps when beam is straight).
    if #visible_points == 2 then
        DrawLine(
            p_start.x, p_start.y, p_end.x, p_end.y,
            col[1], col[2], col[3], alpha * 0.26, beam_w + 2.2
        )
    end

    local previous = nil
    for i = 1, #band_points do
        local point = band_points[i]
        if point and point.x and point.y and point.u then
            if previous then
                local normalized = clamp(((previous.u + point.u) * 0.5) / math.max(max_u, 0.0001), 0, 1)
                local white_mix = clamp(1 - math.abs((normalized - 0.5) * 2), 0, 1) * 0.78
                local rr = col[1] + (1 - col[1]) * white_mix
                local gg = col[2] + (1 - col[2]) * white_mix
                local bb = col[3] + (1 - col[3]) * white_mix

                if #visible_points > 2 then
                    DrawLine(
                        previous.x, previous.y, point.x, point.y,
                        col[1], col[2], col[3], alpha * 0.24, beam_w + 2.0
                    )
                end
                DrawLine(
                    previous.x, previous.y, point.x, point.y,
                    rr, gg, bb, alpha * 0.96, beam_w
                )
            end
            previous = point
        end
    end

    -- Crisp highlight spine.
    if #visible_points == 2 then
        DrawLine(
            p_start.x, p_start.y, p_end.x, p_end.y,
            1, 1, 1, alpha * 0.62, math.max(1.0, beam_w * 0.36)
        )
    else
        for i = 2, #band_points do
            local a, b = band_points[i - 1], band_points[i]
            if a and b then
                DrawLine(a.x, a.y, b.x, b.y, 1, 1, 1, alpha * 0.55, math.max(1.0, beam_w * 0.36))
            end
        end
    end
end


function FALLEN_BT_DRAW_LAVA(
    tr,
    points,
    reveal,
    alpha,
    thick
)
    if type(points) ~= "table"
        or #points < 2
        or type(DrawLine) ~= "function"
    then
        return
    end

    local max_u = clamp(tonumber(reveal) or 0, 0, 1)
    if max_u <= 0.001 then
        return
    end

    tr._revealed_points = tr._revealed_points or {}
    local visible_points = FALLEN_BT_REVEALED_POINTS(points, max_u, tr._revealed_points)
    if #visible_points < 2 then
        return
    end

    tr._band_points = tr._band_points or {}
    local band_points = FALLEN_BT_COLLINEAR_BANDS(visible_points, 6, tr._band_points)
    if #band_points < 2 then
        return
    end

    local beam_w = clamp((tonumber(thick) or 2) * 1.45, 2.2, 9.5)
    local p_start = band_points[1]
    local p_end = band_points[#band_points]

    if #visible_points == 2 then
        DrawLine(
            p_start.x, p_start.y, p_end.x, p_end.y,
            1.0, 0.48, 0.04, alpha * 0.28, beam_w + 2.2
        )
    end

    local prev_x, prev_y, prev_u = nil, nil, nil
    for i = 1, #band_points do
        local point = band_points[i]
        if point and point.x and point.y and point.u then
            local cur_x, cur_y, cur_u = point.x, point.y, point.u
            if prev_x ~= nil then
                local normalized = clamp(((prev_u + cur_u) * 0.5) / math.max(max_u, 0.0001), 0, 1)
                local center_mix = clamp(1 - math.abs((normalized - 0.5) * 2), 0, 1)
                local rr = 1.0
                local gg = 0.88 + (0.34 - 0.88) * center_mix
                local bb = 0.06 + (0.02 - 0.06) * center_mix

                if #visible_points > 2 then
                    DrawLine(
                        prev_x, prev_y, cur_x, cur_y,
                        1.0, 0.48, 0.04, alpha * 0.26, beam_w + 2.0
                    )
                end
                DrawLine(
                    prev_x, prev_y, cur_x, cur_y,
                    rr, gg, bb, alpha * 0.96, beam_w
                )
            end
            prev_x, prev_y, prev_u = cur_x, cur_y, cur_u
        end
    end

    if #visible_points == 2 then
        DrawLine(
            p_start.x, p_start.y, p_end.x, p_end.y,
            1.0, 0.84, 0.28, alpha * 0.72, math.max(1.0, beam_w * 0.38)
        )
    else
        for i = 2, #band_points do
            local a, b = band_points[i - 1], band_points[i]
            if a and b then
                DrawLine(a.x, a.y, b.x, b.y, 1.0, 0.84, 0.28, alpha * 0.65, math.max(1.0, beam_w * 0.38))
            end
        end
    end
end

function FALLEN_BT_ANIMATION_NAME()
    local name = tostring(S.bullet_tracer_animation or "None")

    if name ~= "None" and name ~= "Sway" and name ~= "Wave" then
        name = "None"
        S.bullet_tracer_animation = name
    end

    A.bt_animation_cache_name = name
    return name
end


function FALLEN_BT_APPLY_ANIMATION(tr, points)
    if type(points) ~= "table" or #points < 2 then
        return points
    end

    local mode = FALLEN_BT_ANIMATION_NAME()
    if mode == "None" then
        return points
    end

    local now = tick()
    local seed = tonumber(tr and tr.seed) or 1
    tr._anim_points = tr._anim_points or {}
    local out = tr._anim_points
    local old_count = #out
    local count = 0
    local total = #points

    for i = 1, total do
        local point = points[i]
        if point and point.x and point.y and point.u then
            local px, py = point.x, point.y
            local p0 = points[i > 1 and i - 1 or 1]
            local p1 = points[i < total and i + 1 or total]

            if p0 and p1 and p0.x and p0.y and p1.x and p1.y then
                local dx = p1.x - p0.x
                local dy = p1.y - p0.y
                local len = math.sqrt(dx * dx + dy * dy)

                if len > 0.01 then
                    local u = clamp(tonumber(point.u) or 0, 0, 1)
                    local edge = math.sin(u * math.pi)
                    local offset

                    if mode == "Sway" then
                        offset = math.sin(now * 1.95 + seed * 0.011 + u * 5.0) * 1.55 * edge
                    else
                        offset = math.sin(now * 3.00 + seed * 0.013 + u * 12.0) * 2.15 * edge
                    end

                    px = px + (-dy / len) * offset
                    py = py + (dx / len) * offset
                end
            end

            count = count + 1
            local o = out[count] or {}
            out[count] = o
            o.x, o.y, o.u = px, py, point.u
            o.wx, o.wy, o.wz = point.wx, point.wy, point.wz
        end
    end

    for i = count + 1, old_count do out[i] = nil end
    return count >= 2 and out or points
end

function FALLEN_BT_DRAW_PATH(
    tr,
    points,
    reveal,
    alpha,
    thick
)
    if type(points) ~= "table"
        or #points < 2
        or type(DrawLine) ~= "function"
    then
        return
    end

    local style = FALLEN_BT_STYLE_INDEX()

    if style == 3 then
        FALLEN_BT_DRAW_WATER(tr, points, reveal, alpha, thick)
        return
    elseif style == 4 then
        FALLEN_BT_DRAW_LAVA(tr, points, reveal, alpha, thick)
        return
    end

    local max_u = clamp(reveal, 0, 1)
    tr._revealed_points = tr._revealed_points or {}
    local visible_points = FALLEN_BT_REVEALED_POINTS(points, max_u, tr._revealed_points)
    if #visible_points < 2 then
        return
    end

    local beam_w = clamp((tonumber(thick) or 2) * 1.45, 2.2, 9.5)
    local now = tick()
    local seed = tr.seed or 1
    local col = style ~= 2 and FALLEN_BT_COLOR() or nil

    if style == 2 then
        tr._band_points = tr._band_points or {}
        local band_points = FALLEN_BT_COLLINEAR_BANDS(visible_points, 8, tr._band_points)
        if #band_points < 2 then return end

        local p_start = band_points[1]
        local p_end = band_points[#band_points]
        local outer_hue = ((now * 0.14 + (seed % 97) / 97) % 1)
        local o_r, o_g, o_b = hsv_to_rgb(outer_hue, 0.85, 1)
        if #visible_points == 2 then
            DrawLine(p_start.x, p_start.y, p_end.x, p_end.y, o_r, o_g, o_b, alpha * 0.24, beam_w + 2.2)
        end

        local prev_x, prev_y, prev_u = nil, nil, nil
        for i = 1, #band_points do
            local point = band_points[i]
            if point and point.x and point.y and point.u then
                local px, py, pu = point.x, point.y, point.u
                if prev_x ~= nil then
                    local mid_u = (prev_u + pu) * 0.5
                    local hue = (now * 0.16 + mid_u * 0.90 + (seed % 97) / 97) % 1
                    local rr, gg, bb = hsv_to_rgb(hue, 0.88, 1)
                    if #visible_points > 2 then
                        DrawLine(prev_x, prev_y, px, py, rr, gg, bb, alpha * 0.24, beam_w + 2.0)
                    end
                    DrawLine(prev_x, prev_y, px, py, rr, gg, bb, alpha * 0.96, beam_w)
                end
                prev_x, prev_y, prev_u = px, py, pu
            end
        end

        if #visible_points == 2 then
            DrawLine(p_start.x, p_start.y, p_end.x, p_end.y, 1, 1, 1, alpha * 0.58, math.max(1.0, beam_w * 0.36))
        else
            for i = 2, #band_points do
                local a, b = band_points[i - 1], band_points[i]
                if a and b then
                    DrawLine(a.x, a.y, b.x, b.y, 1, 1, 1, alpha * 0.52, math.max(1.0, beam_w * 0.36))
                end
            end
        end
        return
    end

    local prev_x, prev_y = nil, nil
    for i = 1, #visible_points do
        local point = visible_points[i]
        if point and point.x and point.y and point.u then
            local px, py = point.x, point.y
            if prev_x ~= nil then
                if style == 1 then
                    local bolt_w = clamp(beam_w * 0.82, 1.8, 7.2)
                    DrawLine(prev_x, prev_y, px, py, col[1], col[2], col[3], alpha * 0.26, bolt_w + 2.0)
                    DrawLine(prev_x, prev_y, px, py, col[1], col[2], col[3], alpha * 0.96, bolt_w)
                    DrawLine(prev_x, prev_y, px, py, 1, 1, 1, alpha * 0.72, math.max(1.0, bolt_w * 0.38))
                else
                    local core_r = col[1] + (1 - col[1]) * 0.72
                    local core_g = col[2] + (1 - col[2]) * 0.72
                    local core_b = col[3] + (1 - col[3]) * 0.72
                    DrawLine(prev_x, prev_y, px, py, col[1], col[2], col[3], alpha * 0.28, beam_w + 2.2)
                    DrawLine(prev_x, prev_y, px, py, col[1], col[2], col[3], alpha * 0.96, beam_w)
                    DrawLine(prev_x, prev_y, px, py, core_r, core_g, core_b, alpha * 0.76, math.max(1.0, beam_w * 0.40))
                end
            end
            prev_x, prev_y = px, py
        end
    end
end

function FALLEN_BT_CAMERA_CLIP_INFO()
    local cam_pos, cam_rot = nil, nil
    if aim then
        if type(aim.get_camera_position) == "function" then
            local ok_p, p = pcall(aim.get_camera_position)
            if ok_p then cam_pos = p end
        end
        if type(aim.get_camera_rotation) == "function" then
            local ok_r, r = pcall(aim.get_camera_rotation)
            if ok_r then cam_rot = r end
        end
    end
    if (not cam_pos or type(cam_rot) ~= "table" or #cam_rot < 9) and rbx and type(rbx.camera) == "function" then
        pcall(function()
            local cam = rbx.camera()
            if cam then
                if not cam_pos then cam_pos = cam:camera_pos() end
                if type(cam_rot) ~= "table" or #cam_rot < 9 then cam_rot = cam:camera_rotation() end
            end
        end)
    end
    if not cam_pos or cam_pos.X == nil or type(cam_rot) ~= "table" or #cam_rot < 9 then
        return nil
    end
    local fx = -(tonumber(cam_rot[3]) or 0)
    local fy = -(tonumber(cam_rot[6]) or 0)
    local fz = -(tonumber(cam_rot[9]) or 1)
    local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
    if flen < 0.0001 then
        return nil
    end
    fx, fy, fz = fx / flen, fy / flen, fz / flen
    return tonumber(cam_pos.X), tonumber(cam_pos.Y), tonumber(cam_pos.Z), fx, fy, fz
end

function FALLEN_BT_CLIP_SEGMENT(ax, ay, az, au, bx, by, bz, bu, cx, cy, cz, fx, fy, fz)
    if cx == nil then
        return ax, ay, az, au, bx, by, bz, bu
    end
    local near_z = 0.28
    local da = (ax - cx) * fx + (ay - cy) * fy + (az - cz) * fz
    local db = (bx - cx) * fx + (by - cy) * fy + (bz - cz) * fz
    if da < near_z and db < near_z then
        return nil
    end
    if da < near_z then
        local denom = db - da
        if math.abs(denom) < 1e-6 then return nil end
        local t = clamp((near_z - da) / denom, 0, 1)
        ax = ax + (bx - ax) * t
        ay = ay + (by - ay) * t
        az = az + (bz - az) * t
        au = au + (bu - au) * t
    elseif db < near_z then
        local denom = db - da
        if math.abs(denom) < 1e-6 then return nil end
        local t = clamp((near_z - da) / denom, 0, 1)
        bx = ax + (bx - ax) * t
        by = ay + (by - ay) * t
        bz = az + (bz - az) * t
        bu = au + (bu - au) * t
    end
    return ax, ay, az, au, bx, by, bz, bu
end

function FALLEN_BT_WORLD_PATH(tr)
    if type(tr) ~= "table" then return {} end

    local style = FALLEN_BT_STYLE_INDEX()
    local anim = FALLEN_BT_ANIMATION_NAME()
    local want_steps = 1
    if tr.auto_prediction == true and (tonumber(tr.prediction_time) or 0) > 0.0001 then
        want_steps = 12
    elseif style == 1 then
        want_steps = 9
    elseif anim ~= "None" then
        want_steps = 8
    end

    if type(tr._world_points) == "table"
        and tr._world_steps == want_steps
        and tr._world_style == style
        and tr._world_anim == anim
    then
        return tr._world_points
    end

    local out = {}

    if tr.auto_prediction == true and (tonumber(tr.prediction_time) or 0) > 0.0001 then
        local total_time = clamp(tonumber(tr.prediction_time) or 0, 0, 3)
        local gravity = tonumber(tr.gravity) or 0
        local drop = 0.5 * gravity * total_time * total_time
        local impact_x = tr.tx
        local impact_y = tr.ty - drop
        local impact_z = tr.tz
        local vx = (impact_x - tr.ox) / total_time
        local vy = (impact_y - tr.oy) / total_time + 0.5 * gravity * total_time
        local vz = (impact_z - tr.oz) / total_time

        for i = 0, want_steps do
            local u = i / want_steps
            local t = total_time * u
            out[#out + 1] = {
                X = tr.ox + vx * t,
                Y = tr.oy + vy * t - 0.5 * gravity * t * t,
                Z = tr.oz + vz * t,
                u = u,
            }
        end
    elseif style == 1 then
        -- Static 3D world-space zig-zag locked by seed so lightning never vibrates per frame.
        local dx = tr.tx - tr.ox
        local dy = tr.ty - tr.oy
        local dz = tr.tz - tr.oz
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        local s1x, s1y, s1z = 1, 0, 0
        local s2x, s2y, s2z = 0, 1, 0
        if dist > 0.05 then
            local fx, fy, fz = dx / dist, dy / dist, dz / dist
            local rx, ry, rz = 0, 1, 0
            if math.abs(fy) > 0.90 then
                rx, ry, rz = 1, 0, 0
            end
            local cx = fy * rz - fz * ry
            local cy = fz * rx - fx * rz
            local cz = fx * ry - fy * rx
            local clen = math.sqrt(cx * cx + cy * cy + cz * cz)
            if clen > 0.001 then
                s1x, s1y, s1z = cx / clen, cy / clen, cz / clen
                s2x = fy * s1z - fz * s1y
                s2y = fz * s1x - fx * s1z
                s2z = fx * s1y - fy * s1x
            end
        end
        local seed = tonumber(tr.seed) or 1
        local max_amp = math.min(0.45, dist * 0.025)
        for i = 0, want_steps do
            local u = i / want_steps
            local wx = tr.ox + dx * u
            local wy = tr.oy + dy * u
            local wz = tr.oz + dz * u
            if i > 0 and i < want_steps and max_amp > 0.005 then
                local env = math.sin(u * math.pi) * max_amp
                local j1 = math.sin(u * 29 + seed * 0.13) * env
                local j2 = math.cos(u * 41 + seed * 0.07) * env * 0.55
                wx = wx + s1x * j1 + s2x * j2
                wy = wy + s1y * j1 + s2y * j2
                wz = wz + s1z * j1 + s2z * j2
            end
            out[#out + 1] = { X = wx, Y = wy, Z = wz, u = u }
        end
    else
        for i = 0, want_steps do
            local u = i / want_steps
            out[#out + 1] = {
                X = tr.ox + (tr.tx - tr.ox) * u,
                Y = tr.oy + (tr.ty - tr.oy) * u,
                Z = tr.oz + (tr.tz - tr.oz) * u,
                u = u,
            }
        end
    end

    tr._world_steps = want_steps
    tr._world_style = style
    tr._world_anim = anim
    tr._world_points = out
    return out
end

function FALLEN_BT_PROJECT_CACHED_PATH(tr, reveal)
    local world_points = FALLEN_BT_WORLD_PATH(tr)
    tr._screen_points = tr._screen_points or {}
    local out = tr._screen_points
    local old_count = #out
    local count = 0

    if #world_points < 2 then
        for i = 1, old_count do out[i] = nil end
        return out
    end

    local cx, cy, cz, fx, fy, fz
    local fc = FALLEN_BT.frame_clip
    if fc then
        if fc.valid then
            cx, cy, cz, fx, fy, fz = fc.cx, fc.cy, fc.cz, fc.fx, fc.fy, fc.fz
        end
    else
        cx, cy, cz, fx, fy, fz = FALLEN_BT_CAMERA_CLIP_INFO()
    end
    local max_u = reveal ~= nil and clamp(tonumber(reveal) or 1, 0.001, 1) or 1
    local v0 = FALLEN_BT_SCRATCH_V0
    local v1 = FALLEN_BT_SCRATCH_V1

    if #world_points == 2 then
        local w0, w1 = world_points[1], world_points[2]
        local ex = w0.X + (w1.X - w0.X) * max_u
        local ey = w0.Y + (w1.Y - w0.Y) * max_u
        local ez = w0.Z + (w1.Z - w0.Z) * max_u
        local ax, ay, az, au, bx, by, bz, bu = FALLEN_BT_CLIP_SEGMENT(
            w0.X, w0.Y, w0.Z, 0,
            ex, ey, ez, max_u,
            cx, cy, cz, fx, fy, fz
        )
        if ax then
            v0.X, v0.Y, v0.Z = ax, ay, az
            v1.X, v1.Y, v1.Z = bx, by, bz
            local s0 = FALLEN_BT_PROJECT(v0)
            local s1 = FALLEN_BT_PROJECT(v1)
            if s0 and s1 then
                count = 2
                out[1] = out[1] or {}
                out[1].x, out[1].y, out[1].u = s0.X, s0.Y, au
                out[1].wx, out[1].wy, out[1].wz = ax, ay, az
                out[2] = out[2] or {}
                out[2].x, out[2].y, out[2].u = s1.X, s1.Y, bu
                out[2].wx, out[2].wy, out[2].wz = bx, by, bz
            end
        end
        for i = count + 1, old_count do out[i] = nil end
        return out
    end

    for i = 1, #world_points - 1 do
        local w0 = world_points[i]
        local w1 = world_points[i + 1]
        if w0.u <= max_u + 0.000001 then
            local u1 = w1.u
            local x1, y1, z1 = w1.X, w1.Y, w1.Z
            if u1 > max_u and (u1 - w0.u) > 0.000001 then
                local frac = clamp((max_u - w0.u) / (u1 - w0.u), 0, 1)
                x1 = w0.X + (w1.X - w0.X) * frac
                y1 = w0.Y + (w1.Y - w0.Y) * frac
                z1 = w0.Z + (w1.Z - w0.Z) * frac
                u1 = max_u
            end
            local ax, ay, az, au, bx, by, bz, bu = FALLEN_BT_CLIP_SEGMENT(
                w0.X, w0.Y, w0.Z, w0.u,
                x1, y1, z1, u1,
                cx, cy, cz, fx, fy, fz
            )
            if ax then
                if count == 0 then
                    v0.X, v0.Y, v0.Z = ax, ay, az
                    local s0 = FALLEN_BT_PROJECT(v0)
                    if s0 then
                        count = count + 1
                        local o = out[count] or {}
                        out[count] = o
                        o.x, o.y, o.u = s0.X, s0.Y, au
                        o.wx, o.wy, o.wz = ax, ay, az
                    end
                end
                v1.X, v1.Y, v1.Z = bx, by, bz
                local s1 = FALLEN_BT_PROJECT(v1)
                if s1 then
                    count = count + 1
                    local o = out[count] or {}
                    out[count] = o
                    o.x, o.y, o.u = s1.X, s1.Y, bu
                    o.wx, o.wy, o.wz = bx, by, bz
                end
            end
        end
    end

    for i = count + 1, old_count do out[i] = nil end
    return out
end

function FALLEN_BT_DRAW_ONE(tr, age, life)
    local reveal_time =
        clamp(
            tonumber(S.bullet_tracer_reveal) or 0.22,
            0.03,
            1.50
        )

    local reveal_raw =
        clamp(
            age / reveal_time,
            0,
            1
        )

    local reveal =
        reveal_raw
        * reveal_raw
        * (3 - 2 * reveal_raw)

    local fade =
        clamp(
            1 - age / life,
            0,
            1
        )

    local col = FALLEN_BT_COLOR()
    local alpha = fade * (col[4] or 1)

    local thick =
        clamp(
            tonumber(S.bullet_tracer_thickness) or 2,
            1,
            6
        )

    if alpha <= 0.002 then
        return
    end

    local points =
        FALLEN_BT_PROJECT_CACHED_PATH(
            tr,
            reveal
        )

    points =
        FALLEN_BT_APPLY_ANIMATION(
            tr,
            points
        )

    FALLEN_BT_DRAW_PATH(
        tr,
        points,
        reveal,
        alpha,
        thick
    )
end
function FALLEN_BT_TEST_IMAGE_GET()
    local handle = FALLEN_BT_WATER_IMAGE_GET()

    if not handle then
        local ok, galaxy = pcall(FALLEN_GALAXY_IMAGE_GET)
        if ok and galaxy then
            handle = galaxy
        end
    end

    return handle
end

function FALLEN_BT_TEST_VEC3(x, y, z)
    if type(Vector3) == "function" then
        local ok, v = pcall(Vector3, x, y, z)
        if ok and v then return v end
    end

    if type(Vector3) == "table" then
        local ctor = Vector3.new or Vector3.New
        if type(ctor) == "function" then
            local ok, v = pcall(ctor, x, y, z)
            if ok and v then return v end
        end
    end

    return { X = x, Y = y, Z = z }
end

function FALLEN_BT_TEST_NORM(x, y, z, fx, fy, fz)
    local len = math.sqrt(x * x + y * y + z * z)
    if len < 0.0001 then
        return fx or 0, fy or 0, fz or -1
    end
    return x / len, y / len, z / len
end

function FALLEN_BT_TEST_LOCAL_POS()
    if rbx and type(rbx.local_hrp) == "function" then
        local ok_hrp, hrp = pcall(rbx.local_hrp)
        if ok_hrp and hrp then
            local ok_pos, pos = pcall(function() return hrp:get_position() end)
            if ok_pos and pos then
                return tonumber(pos.X) or 0, tonumber(pos.Y) or 0, tonumber(pos.Z) or 0
            end
        end
    end

    return nil
end

function FALLEN_BT_TEST_CAMERA_BASIS()
    local fx, fy, fz = 0, 0, -1
    local rx, ry, rz = 1, 0, 0
    local ux, uy, uz = 0, 1, 0

    if camera then
        local fn = camera.get_look_vector or camera.GetLookVector
        if type(fn) == "function" then
            local ok, v = pcall(fn)
            if ok and v then
                fx, fy, fz = FALLEN_BT_TEST_NORM(tonumber(v.X) or tonumber(v.x) or 0, tonumber(v.Y) or tonumber(v.y) or 0, tonumber(v.Z) or tonumber(v.z) or -1, 0, 0, -1)
                rx, ry, rz = FALLEN_BT_TEST_NORM(-fz, 0, fx, 1, 0, 0)
                ux, uy, uz = FALLEN_BT_TEST_NORM(0, 1, 0, 0, 1, 0)
                return fx, fy, fz, rx, ry, rz, ux, uy, uz
            end
        end
    end

    if aim and type(aim.get_camera_rotation) == "function" then
        local ok, rot = pcall(aim.get_camera_rotation)
        if ok and type(rot) == "table" then
            fx, fy, fz = FALLEN_BT_TEST_NORM(-(tonumber(rot[7]) or 0), -(tonumber(rot[8]) or 0), -(tonumber(rot[9]) or 1), 0, 0, -1)
            rx, ry, rz = FALLEN_BT_TEST_NORM(tonumber(rot[1]) or 1, tonumber(rot[2]) or 0, tonumber(rot[3]) or 0, 1, 0, 0)
            ux, uy, uz = FALLEN_BT_TEST_NORM(tonumber(rot[4]) or 0, tonumber(rot[5]) or 1, tonumber(rot[6]) or 0, 0, 1, 0)
            return fx, fy, fz, rx, ry, rz, ux, uy, uz
        end
    end

    if rbx and type(rbx.camera) == "function" then
        local ok_cam, cam = pcall(rbx.camera)
        if ok_cam and cam then
            local ok_rot, rot = pcall(function() return cam:camera_rotation() end)
            if ok_rot and type(rot) == "table" then
                fx, fy, fz = FALLEN_BT_TEST_NORM(-(tonumber(rot[7]) or 0), -(tonumber(rot[8]) or 0), -(tonumber(rot[9]) or 1), 0, 0, -1)
                rx, ry, rz = FALLEN_BT_TEST_NORM(tonumber(rot[1]) or 1, tonumber(rot[2]) or 0, tonumber(rot[3]) or 0, 1, 0, 0)
                ux, uy, uz = FALLEN_BT_TEST_NORM(tonumber(rot[4]) or 0, tonumber(rot[5]) or 1, tonumber(rot[6]) or 0, 0, 1, 0)
            end
        end
    end

    return fx, fy, fz, rx, ry, rz, ux, uy, uz
end

function FALLEN_BT_TEST_IMAGE_DRAW(handle, x, y, w, h, alpha, rounding, u0, v0, u1, v1, r, g, b)
    if not handle or type(DrawImage) ~= "function" or alpha <= 0.002 then
        return false
    end

    r = tonumber(r) or 1
    g = tonumber(g) or 1
    b = tonumber(b) or 1
    rounding = rounding or math.max(2, math.min(w, h) * 0.16)

    if u0 ~= nil and v0 ~= nil and u1 ~= nil and v1 ~= nil then
        local ok = pcall(DrawImage, handle, x, y, w, h, r, g, b, alpha, rounding, u0, v0, u1, v1)
        if ok then return true end
    end

    return pcall(DrawImage, handle, x, y, w, h, r, g, b, alpha, rounding) == true
end

function FALLEN_BT_TEST_DRAW_LABEL(x, y, text_value, alpha)
    if type(DrawTextWithOutline) == "function" then
        DrawTextWithOutline(x, y, text_value, 1, 1, 1, alpha, 0, 0, 0, math.min(1, alpha + 0.15))
    elseif type(DrawText) == "function" then
        DrawText(x, y, text_value, 1, 1, 1, alpha)
    end
end

function FALLEN_BT_TEST_DRAW_LINE_BASE(points, rr, gg, bb, alpha, thick)
    if type(DrawLine) ~= "function" or type(points) ~= "table" or #points < 2 then
        return
    end

    for i = 2, #points do
        local p0 = points[i - 1]
        local p1 = points[i]
        DrawLine(p0.x, p0.y, p1.x, p1.y, rr, gg, bb, alpha * 0.12, thick + 9)
        DrawLine(p0.x, p0.y, p1.x, p1.y, rr, gg, bb, alpha * 0.24, thick + 5)
        DrawLine(p0.x, p0.y, p1.x, p1.y, 1, 1, 1, alpha * 0.58, math.max(1, thick))
    end
end

function FALLEN_BT_TEST_DRAW_IMAGE_SEGMENT(handle, p0, p1, h, alpha, rr, gg, bb, u0, v0, u1, v1, extra_w)
    if not p0 or not p1 or type(DrawLine) ~= "function" then
        return
    end
    local w = clamp((tonumber(h) or 4) * 0.45, 1.5, 8.0)
    DrawLine(p0.x, p0.y, p1.x, p1.y, rr or 1, gg or 1, bb or 1, alpha or 1, w)
end

function FALLEN_BT_TEST_DRAW_PATH_IMAGES(handle, points, rr, gg, bb, alpha, band_h, glow_h, dense_step)
    if type(points) ~= "table" or #points < 2 or type(DrawLine) ~= "function" then
        return
    end

    local outer_w = clamp((tonumber(glow_h) or 14) * 0.36, 2.5, 9.0)
    local inner_w = clamp((tonumber(band_h) or 8) * 0.42, 1.5, 6.0)
    for i = 2, #points do
        local p0 = points[i - 1]
        local p1 = points[i]
        DrawLine(p0.x, p0.y, p1.x, p1.y, rr, gg, bb, (alpha or 1) * 0.28, outer_w)
        DrawLine(p0.x, p0.y, p1.x, p1.y, 1, 1, 1, alpha or 1, inner_w)
    end
end

function FALLEN_BT_TEST_MODE_DRAW(handle, mode, points, col, alpha)
    if type(points) ~= "table" or #points < 2 then
        return
    end

    local rr, gg, bb = col[1] or 1, col[2] or 1, col[3] or 1
    local label_x = points[1].x
    local label_y = points[1].y - 20

    if mode == 1 then
        FALLEN_BT_TEST_DRAW_LABEL(label_x, label_y, "1 Solid", alpha * 0.95)
        FALLEN_BT_TEST_DRAW_LINE_BASE(points, rr, gg, bb, alpha, 2.0)
        FALLEN_BT_TEST_DRAW_PATH_IMAGES(handle, points, rr, gg, bb, alpha * 0.90, 10, 18, 1)
        return
    end

    if mode == 2 then
        FALLEN_BT_TEST_DRAW_LABEL(label_x, label_y, "2 Core", alpha * 0.95)
        FALLEN_BT_TEST_DRAW_LINE_BASE(points, rr, gg, bb, alpha, 2.4)
        FALLEN_BT_TEST_DRAW_PATH_IMAGES(handle, points, rr, gg, bb, alpha * 0.70, 8, 14, 1)

        local tip = points[#points]
        if tip and type(DrawBoxFilled) == "function" then
            DrawBoxFilled(tip.x - 4, tip.y - 4, tip.x + 4, tip.y + 4, 1, 1, 1, alpha)
        end
        return
    end

    if mode == 3 then
        FALLEN_BT_TEST_DRAW_LABEL(label_x, label_y, "3 Ribbon", alpha * 0.95)
        FALLEN_BT_TEST_DRAW_LINE_BASE(points, rr, gg, bb, alpha * 0.72, 1.8)
        FALLEN_BT_TEST_DRAW_PATH_IMAGES(handle, points, rr, gg, bb, alpha * 0.95, 14, 24, 1)
        return
    end

    if mode == 4 then
        FALLEN_BT_TEST_DRAW_LABEL(label_x, label_y, "4 Double", alpha * 0.95)
        if type(DrawLine) == "function" then
            for i = 2, #points do
                local p0 = points[i - 1]
                local p1 = points[i]
                local dx = p1.x - p0.x
                local dy = p1.y - p0.y
                local len = math.sqrt(dx * dx + dy * dy)
                local nx, ny = 0, 1
                if len > 0.01 then
                    nx, ny = -dy / len, dx / len
                end

                local left0 = { x = p0.x - nx * 5, y = p0.y - ny * 5 }
                local left1 = { x = p1.x - nx * 5, y = p1.y - ny * 5 }
                local right0 = { x = p0.x + nx * 5, y = p0.y + ny * 5 }
                local right1 = { x = p1.x + nx * 5, y = p1.y + ny * 5 }

                DrawLine(left0.x, left0.y, left1.x, left1.y, rr, gg, bb, alpha * 0.10, 7)
                DrawLine(right0.x, right0.y, right1.x, right1.y, rr, gg, bb, alpha * 0.10, 7)
                FALLEN_BT_TEST_DRAW_IMAGE_SEGMENT(handle, left0, left1, 7, alpha * 0.90, 1, 1, 1, 0.12, 0.30, 0.88, 0.70, 6)
                FALLEN_BT_TEST_DRAW_IMAGE_SEGMENT(handle, right0, right1, 7, alpha * 0.90, 1, 1, 1, 0.12, 0.30, 0.88, 0.70, 6)
            end
        end
        return
    end

    FALLEN_BT_TEST_DRAW_LABEL(label_x, label_y, "5 Tip", alpha * 0.95)
    FALLEN_BT_TEST_DRAW_LINE_BASE(points, rr, gg, bb, alpha * 0.92, 2.6)

    local tail_count = math.min(5, #points)
    if type(DrawBoxFilled) == "function" then
        for i = #points - tail_count + 1, #points do
            local p = points[i]
            if p then
                local t = (#points == 1) and 1 or (i - (#points - tail_count)) / math.max(1, tail_count)
                local size = 3 + 5 * t
                DrawBoxFilled(p.x - size * 0.5, p.y - size * 0.5, p.x + size * 0.5, p.y + size * 0.5, 1, 1, 1, alpha * (0.45 + 0.55 * t))
            end
        end
    end
end

function FALLEN_BT_TEST_DRAW()
    if S.bullet_tracer_image_test_enabled ~= true then
        return
    end

    local handle = nil

    local ox, oy, oz = FALLEN_BT_TEST_LOCAL_POS()
    if not ox then
        return
    end

    local fx, fy, fz, rx, ry, rz, ux, uy, uz = FALLEN_BT_TEST_CAMERA_BASIS()
    local col = FALLEN_BT_COLOR()
    local base_x = ox + fx * 7.0 + ux * 2.2
    local base_y = oy + fy * 7.0 + uy * 2.2
    local base_z = oz + fz * 7.0 + uz * 2.2

    for mode = 1, 5 do
        local lane = mode - 3
        local lane_offset = lane * 2.45
        local points = {}
        local steps = 18

        for i = 0, steps do
            local u = i / steps
            local length = 1.0 + 9.5 * u
            local side_wave = 0
            local vertical_arc = math.sin(u * math.pi) * 0.55

            if mode == 2 then
                vertical_arc = vertical_arc + u * 0.30
            elseif mode == 3 then
                side_wave = math.sin(u * math.pi * 2.0) * 0.35
            elseif mode == 4 then
                vertical_arc = vertical_arc * 0.45
            elseif mode == 5 then
                vertical_arc = vertical_arc + u * 0.55
            end

            local wx = base_x + rx * (lane_offset + side_wave) + fx * length
            local wy = base_y + ry * (lane_offset + side_wave) + fy * length + vertical_arc
            local wz = base_z + rz * (lane_offset + side_wave) + fz * length
            local screen = FALLEN_BT_PROJECT(FALLEN_BT_TEST_VEC3(wx, wy, wz))

            if screen then
                points[#points + 1] = { x = screen.X, y = screen.Y, u = u }
            end
        end

        if #points >= 2 then
            FALLEN_BT_TEST_MODE_DRAW(handle, mode, points, col, 0.92)
        end
    end
end

function FALLEN_BT_DRAW()
    if type(FALLEN_BT.items) ~= "table" then
        FALLEN_BT.items = {}
    end

    if #FALLEN_BT.items == 0 then
        FALLEN_BT.frame_clip = nil
        return
    end

    local now = tick()

    local life =
        clamp(
            tonumber(S.bullet_tracer_life) or 1.2,
            0.10,
            8.0
        )

    local cx, cy, cz, fx, fy, fz = FALLEN_BT_CAMERA_CLIP_INFO()
    local fc = FALLEN_BT.frame_clip
    if type(fc) ~= "table" then
        fc = {}
        FALLEN_BT.frame_clip = fc
    end
    if cx ~= nil then
        fc.valid, fc.cx, fc.cy, fc.cz, fc.fx, fc.fy, fc.fz = true, cx, cy, cz, fx, fy, fz
    else
        fc.valid = false
    end

    for i = #FALLEN_BT.items, 1, -1 do
        local tr = FALLEN_BT.items[i]
        local age = now - (tr.created or now)

        if age > life
            or S.bullet_tracer_enabled ~= true
        then
            if tr then
                tr._world_points = nil
                tr._screen_points = nil
                tr._revealed_points = nil
                tr._anim_points = nil
            end

            table.remove(FALLEN_BT.items, i)
        else
            FALLEN_BT_DRAW_ONE(
                tr,
                age,
                life
            )
        end
    end

    fc.valid = false
    FALLEN_BT.frame_clip = nil
end

function FALLEN_BT_TICK()
    if _G.FallenMenuReady ~= true then
        return
    end

    FALLEN_BT_SHOT_TICK()
    FALLEN_BT_DRAW()
    FALLEN_BT_TEST_DRAW()
end

FALLEN_HITFX = FALLEN_HITFX or {
    items = {},
    target_key = nil,
    last_hp = nil,
    last_seen = 0,
    last_spawn = 0,

    -- Hit Effect has its own STRICT BloodPart-only VFX trigger.
    vfx_seen = {},
    vfx_prev_lmb = false,
    vfx_watch_until = 0,
    vfx_shot_time = nil,
    vfx_shot_views = {},
    vfx_shot_view_last = 0,
}

FALLEN_HITFX.vfx_seen =
    FALLEN_HITFX.vfx_seen
    or {}

function FALLEN_HITFX_STYLE_INDEX()
    local style = tostring(S.hit_effect_style or "Spark")

    if A.hitfx_style_cache_name == style then
        return tonumber(A.hitfx_style_cache_index) or 1
    end

    local index = 1
    if style == "Spark" then
        index = 1
    elseif style == "SmokeRing" then
        index = 2
    elseif style == "particles.js" then
        index = 3
    elseif style == "Idk" then
        index = 4
    elseif style == "Cosmos" then
        index = 5
    elseif style == "Ice" then
        index = 6
    elseif style == "Crystal" then
        index = 7
    else
        style = "Spark"
        S.hit_effect_style = style
    end

    A.hitfx_style_cache_name = style
    A.hitfx_style_cache_index = index
    return index
end

function FALLEN_HITFX_IMAGE(
    key,
    url
)
    if key == "hitfx_spark_sheet" then
        return FALLEN_HITFX_SPARK_SHEET_GET()
    elseif key == "hitfx_smokering_sheet" then
        return FALLEN_HITFX_SMOKERING_SHEET_GET()
    elseif key == "hitfx_particles_sheet" then
        return FALLEN_HITFX_PARTICLES_SHEET_GET()
    elseif key == "hitfx_test1_sheet" then
        return FALLEN_HITFX_TEST1_SHEET_GET()
    elseif key == "hitfx_test2_sheet" then
        return FALLEN_HITFX_TEST2_SHEET_GET()
    elseif key == "hitfx_ice_sheet" then
        return FALLEN_HITFX_ICE_SHEET_GET()
    elseif key == "hitfx_crystal_sheet" then
        return FALLEN_HITFX_CRYSTAL_SHEET_GET()
    end

    return
        FALLEN_BT_IMAGE_GET(
            key,
            url
        )
end

function FALLEN_HITFX_DRAW_IMAGE_UV(
    handle,
    x,
    y,
    w,
    h,
    r,
    g,
    b,
    a,
    u0,
    v0,
    u1,
    v1,
    rounding
)
    if not handle
        or type(DrawImage) ~= "function"
        or a <= 0.002
    then
        return false
    end

    local ok = pcall(
        DrawImage,
        handle,
        x,
        y,
        w,
        h,
        r,
        g,
        b,
        a,
        rounding or math.max(2, math.min(w, h) * 0.08),
        u0,
        v0,
        u1,
        v1
    )

    if ok then
        return true
    end

    return pcall(
        DrawImage,
        handle,
        x,
        y,
        w,
        h,
        r,
        g,
        b,
        a,
        rounding or math.max(2, math.min(w, h) * 0.08)
    ) == true
end

function FALLEN_HITFX_DRAW_SHEET_FRAME(
    handle,
    frame,
    cols,
    rows,
    x,
    y,
    w,
    h,
    r,
    g,
    b,
    a,
    rounding
)
    cols = math.max(1, math.floor(cols or 4))
    rows = math.max(1, math.floor(rows or 4))
    local total = cols * rows
    frame = math.floor(clamp(tonumber(frame) or 0, 0, total - 1))
    local cx = frame % cols
    local cy = math.floor(frame / cols)
    local u0 = cx / cols
    local v0 = cy / rows
    local u1 = (cx + 1) / cols
    local v1 = (cy + 1) / rows
    return FALLEN_HITFX_DRAW_IMAGE_UV(handle, x, y, w, h, r, g, b, a, u0, v0, u1, v1, rounding)
end

function FALLEN_HITFX_RAND(seed)
    local x =
        math.sin(
            (seed or 1) * 12.9898
            + 78.233
        ) * 43758.5453

    return x - math.floor(x)
end

function FALLEN_HITFX_DRAW_FALLEN(
    kind,
    sx,
    sy,
    size,
    t,
    alpha,
    col,
    seed
)
    local out =
        1 - (1 - t) * (1 - t)

    local fade =
        math.max(
            0,
            1 - t
        )

    if kind == 1 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_spark_sheet",
            FALLEN_BT_IMAGE.hitfx_spark_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.45 + 0.30 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            1,
            1,
            1,
            alpha * (1 - t * 0.35),
            s * 0.18
        )

        if not drawn then
            local rays = 8
            local inner = size * (0.12 + 0.35 * out)
            local outer = size * (0.45 + 0.85 * out)
            for k = 1, rays do
                local ang = (k / rays) * math.pi * 2 + (seed or 0) * 0.1
                DrawLine(
                    sx + math.cos(ang) * inner,
                    sy + math.sin(ang) * inner,
                    sx + math.cos(ang) * outer,
                    sy + math.sin(ang) * outer,
                    col[1], col[2], col[3],
                    alpha * fade,
                    1.8
                )
            end
            if type(DrawCircleFilled) == "function" then
                DrawCircleFilled(sx, sy, math.max(1.5, size * 0.16 * fade), 1, 1, 1, alpha * 0.9 * fade)
            end
        end

    elseif kind == 2 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_smokering_sheet",
            FALLEN_BT_IMAGE.hitfx_smokering_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.20 + 2.75 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            col[1],
            col[2],
            col[3],
            alpha * 0.95 * fade,
            s * 0.22
        )

        if not drawn and type(DrawCircle) == "function" then
            local r = size * (0.35 + 1.15 * out)
            DrawCircle(sx, sy, r, col[1], col[2], col[3], alpha * 0.85 * fade, 2.2)
            DrawCircle(sx, sy, r * 0.72, col[1], col[2], col[3], alpha * 0.45 * fade, 1.4)
        end

    elseif kind == 3 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_particles_sheet",
            FALLEN_BT_IMAGE.hitfx_particles_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))

        for k = 1, 6 do
            local sd = (seed or 1) + k * 19.73
            local ang = (k / 6) * math.pi * 2 + math.sin(sd) * 0.45
            local spread = size * (0.16 + 1.28 * out) * (0.75 + FALLEN_HITFX_RAND(sd + 2) * 0.55)
            local px = sx + math.cos(ang) * spread
            local py = sy + math.sin(ang) * spread
            local ps = size * (0.42 + FALLEN_HITFX_RAND(sd + 4) * 0.28)
            local rr, gg, bb = col[1], col[2], col[3]
            if k % 2 == 1 then
                rr, gg, bb = 1.0, 0.22, 0.86
            end
            local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
                handle,
                frame,
                4,
                4,
                px - ps * 0.5,
                py - ps * 0.5,
                ps,
                ps,
                rr,
                gg,
                bb,
                alpha * 0.92 * fade,
                ps * 0.20
            )
            if not drawn and type(DrawCircleFilled) == "function" then
                DrawCircleFilled(px, py, math.max(1.5, ps * 0.24 * fade), rr, gg, bb, alpha * 0.9 * fade)
            end
        end

    elseif kind == 4 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_test1_sheet",
            FALLEN_BT_IMAGE.hitfx_test1_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.45 + 0.30 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            col[1],
            col[2],
            col[3],
            alpha * 0.98 * fade,
            s * 0.18
        )

        if not drawn then
            local arm = size * (0.35 + 0.55 * out)
            local rot = out * 0.9
            for k = 0, 3 do
                local ang = rot + k * (math.pi * 0.5)
                DrawLine(sx, sy, sx + math.cos(ang) * arm, sy + math.sin(ang) * arm, col[1], col[2], col[3], alpha * fade, 2.0)
            end
            if type(DrawCircle) == "function" then
                DrawCircle(sx, sy, arm * 0.7, col[1], col[2], col[3], alpha * 0.65 * fade, 1.4)
            end
        end

    elseif kind == 5 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_test2_sheet",
            FALLEN_BT_IMAGE.hitfx_test2_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.45 + 0.30 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            1,
            1,
            1,
            alpha * 0.96 * fade,
            s * 0.18
        )

        if not drawn then
            local d0 = size * 0.16
            local d1 = size * (0.42 + 0.35 * out)
            for k = 0, 3 do
                local ang = math.pi * 0.25 + k * (math.pi * 0.5)
                local ca, sa = math.cos(ang), math.sin(ang)
                DrawLine(sx + ca * d0, sy + sa * d0, sx + ca * d1, sy + sa * d1, col[1], col[2], col[3], alpha * fade, 2.2)
            end
        end

    elseif kind == 6 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_ice_sheet",
            FALLEN_BT_IMAGE.hitfx_ice_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.45 + 0.30 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            0.78,
            0.94,
            1.0,
            alpha * 0.98 * fade,
            s * 0.18
        )

        if not drawn then
            local arm = size * (0.38 + 0.65 * out)
            for k = 0, 5 do
                local ang = k * (math.pi / 3) + 0.2
                DrawLine(sx, sy, sx + math.cos(ang) * arm, sy + math.sin(ang) * arm, 0.78, 0.94, 1.0, alpha * fade, 1.8)
            end
        end

    elseif kind == 7 then
        local handle = FALLEN_HITFX_IMAGE(
            "hitfx_crystal_sheet",
            FALLEN_BT_IMAGE.hitfx_crystal_sheet_url
        )

        local frame = math.floor(clamp(out * 15, 0, 15))
        local s = size * (1.45 + 0.30 * out)
        local drawn = FALLEN_HITFX_DRAW_SHEET_FRAME(
            handle,
            frame,
            4,
            4,
            sx - s * 0.5,
            sy - s * 0.5,
            s,
            s,
            1.0,
            0.78,
            0.78,
            alpha * 0.98 * fade,
            s * 0.18
        )

        if not drawn then
            local rad = size * (0.38 + 0.55 * out)
            for k = 0, 3 do
                local a0 = k * (math.pi * 0.5) + out * 0.4
                local a1 = (k + 1) * (math.pi * 0.5) + out * 0.4
                DrawLine(
                    sx + math.cos(a0) * rad, sy + math.sin(a0) * rad,
                    sx + math.cos(a1) * rad, sy + math.sin(a1) * rad,
                    col[1], col[2], col[3], alpha * fade, 2.0
                )
            end
        end
    end
end

function FALLEN_HITFX_ADD(pos)
    if not pos then
        return
    end

    FALLEN_HITFX.items[#FALLEN_HITFX.items + 1] = {
        x = pos.X,
        y = pos.Y,
        z = pos.Z,
        _base = {
            X = pos.X,
            Y = pos.Y,
            Z = pos.Z,
        },
        _offset = {
            X = pos.X,
            Y = pos.Y,
            Z = pos.Z,
        },
        created = tick(),
        seed =
            (#FALLEN_HITFX.items + 1) * 31
            + math.floor(tick() * 1000),
    }

    while #FALLEN_HITFX.items > 25 do
        table.remove(
            FALLEN_HITFX.items,
            1
        )
    end
end

function FALLEN_HITFX_VFX_KIND(
    inst
)
    if not inst
        or not FALLEN_BT_VFX_INSTANCE_VALID(
            inst
        )
    then
        return nil
    end

    local name = nil

    pcall(function()
        name =
            inst:get_name()
    end)

    name =
        string.lower(
            tostring(
                name or ""
            )
        )

    if name == "bloodpart"
        or string.find(name, "blood", 1, true) ~= nil
    then
        return "bloodpart"
    end

    return nil
end


function FALLEN_HITFX_FOV_RADIUS()
    local base = key_down(0x02) == true and 110 or 150
    if S.silent_enabled == true then
        return math.max(base, (tonumber(S.silent_fov) or 180) + 45)
    end
    return base
end


function FALLEN_HITFX_FOV_CENTER()
    local cx, cy =
        nil,
        nil

    if type(crosshair_pos) == "function" then
        pcall(function()
            local c =
                crosshair_pos()

            if c then
                cx =
                    tonumber(
                        c.X
                        or c.x
                        or c[1]
                    )

                cy =
                    tonumber(
                        c.Y
                        or c.y
                        or c[2]
                    )
            end
        end)
    end

    if (
            cx == nil
            or cy == nil
        )
        and type(FALLEN_CUSTOM_FOV_CENTER) == "function"
    then
        pcall(function()
            cx, cy =
                FALLEN_CUSTOM_FOV_CENTER()
        end)
    end

    return
        tonumber(cx),
        tonumber(cy)
end


function FALLEN_HITFX_CAPTURE_SHOT_VIEW(force)
    local now = tick()

    if force ~= true
        and now - (tonumber(FALLEN_HITFX.vfx_shot_view_last) or 0) < 0.040
    then
        return
    end

    FALLEN_HITFX.vfx_shot_view_last = now

    local cam = nil
    local cam_pos = nil
    local rot = nil
    local fov = nil

    if rbx and type(rbx.camera) == "function" then
        pcall(function() cam = rbx.camera() end)
        if cam then
            pcall(function() cam_pos = cam:camera_pos() end)
            pcall(function() rot = cam:camera_rotation() end)
            pcall(function() fov = cam:camera_fov() end)
        end
    end

    if (not cam_pos or cam_pos.X == nil) and aim and type(aim.get_camera_position) == "function" then
        pcall(function() cam_pos = aim.get_camera_position() end)
    end
    if (type(rot) ~= "table" or #rot < 9) and aim and type(aim.get_camera_rotation) == "function" then
        pcall(function() rot = aim.get_camera_rotation() end)
    end
    if fov == nil and aim and type(aim.get_camera_fov) == "function" then
        pcall(function() fov = aim.get_camera_fov() end)
    end

    if not cam_pos
        or type(rot) ~= "table"
        or #rot < 9
    then
        return
    end

    local dims = nil

    if type(ScreenSize) == "function" then
        pcall(function()
            dims = ScreenSize()
        end)
    end

    if type(dims) ~= "table" then
        return
    end

    local vw = tonumber(dims.Width or dims.width or dims.X or dims.x)
    local vh = tonumber(dims.Height or dims.height or dims.Y or dims.y)

    if not vw or not vh or vw <= 0 or vh <= 0 then
        return
    end

    local cx, cy = FALLEN_HITFX_FOV_CENTER()

    if not cx or not cy then
        cx = vw * 0.5
        cy = vh * 0.5
    end

    fov = tonumber(fov) or math.rad(70)

    if fov > math.pi * 1.25 then
        fov = math.rad(fov)
    end

    fov = clamp(fov, math.rad(20), math.rad(150))

    local snapshot = {
        time = now,
        px = tonumber(cam_pos.X),
        py = tonumber(cam_pos.Y),
        pz = tonumber(cam_pos.Z),
        rx = tonumber(rot[1]),
        ry = tonumber(rot[4]),
        rz = tonumber(rot[7]),
        ux = tonumber(rot[2]),
        uy = tonumber(rot[5]),
        uz = tonumber(rot[8]),
        fx = -tonumber(rot[3]),
        fy = -tonumber(rot[6]),
        fz = -tonumber(rot[9]),
        vw = vw,
        vh = vh,
        cx = tonumber(cx),
        cy = tonumber(cy),
        fov = fov,
        radius = FALLEN_HITFX_FOV_RADIUS(),
    }

    for _, key in ipairs({
        "px", "py", "pz",
        "rx", "ry", "rz",
        "ux", "uy", "uz",
        "fx", "fy", "fz",
        "vw", "vh", "cx", "cy", "fov", "radius",
    }) do
        if snapshot[key] == nil then
            return
        end
    end

    local list = FALLEN_HITFX.vfx_shot_views
    list[#list + 1] = snapshot

    for i = #list, 1, -1 do
        if now - (tonumber(list[i].time) or 0) > 1.05 then
            table.remove(list, i)
        end
    end

    while #list > 32 do
        table.remove(list, 1)
    end
end

function FALLEN_HITFX_FOV_CHECK_SNAPSHOT(pos, snapshot)
    if not pos or type(snapshot) ~= "table" then
        return false, nil
    end

    local dx = tonumber(pos.X) - tonumber(snapshot.px)
    local dy = tonumber(pos.Y) - tonumber(snapshot.py)
    local dz = tonumber(pos.Z) - tonumber(snapshot.pz)

    if not dx or not dy or not dz then
        return false, nil
    end

    local local_x = dx * snapshot.rx + dy * snapshot.ry + dz * snapshot.rz
    local local_y = dx * snapshot.ux + dy * snapshot.uy + dz * snapshot.uz
    local local_z = dx * snapshot.fx + dy * snapshot.fy + dz * snapshot.fz

    if local_z <= 0.001 then
        return false, nil
    end

    local focal = snapshot.vh / (2 * math.tan(snapshot.fov * 0.5))
    if focal <= 0 then
        return false, nil
    end

    local sx = snapshot.vw * 0.5 + (local_x / local_z) * focal
    local sy = snapshot.vh * 0.5 - (local_y / local_z) * focal
    local ddx = sx - snapshot.cx
    local ddy = sy - snapshot.cy
    local dist_sq = ddx * ddx + ddy * ddy
    local radius = tonumber(snapshot.radius) or 40

    return dist_sq <= radius * radius, dist_sq
end

function FALLEN_HITFX_FOV_CHECK_SHOT_VIEWS(pos, max_age)
    local list = FALLEN_HITFX.vfx_shot_views

    if type(list) ~= "table" or #list == 0 then
        return false, nil
    end

    local now = tick()
    local age_limit = tonumber(max_age) or 1.00
    local best_dist_sq = nil

    for i = #list, 1, -1 do
        local snapshot = list[i]
        local age = now - (tonumber(snapshot.time) or 0)

        if age <= age_limit then
            local ok, dist_sq = FALLEN_HITFX_FOV_CHECK_SNAPSHOT(pos, snapshot)

            if ok then
                return true, dist_sq
            end

            if dist_sq ~= nil and (best_dist_sq == nil or dist_sq < best_dist_sq) then
                best_dist_sq = dist_sq
            end
        end
    end

    return false, best_dist_sq
end

function FALLEN_HITFX_FIND_NEW_IMPACT(
    previous,
    current,
    shot_age
)
    if type(current) ~= "table" then
        return nil
    end

    previous =
        type(previous) == "table"
        and previous
        or {}

    shot_age =
        tonumber(shot_age)
        or 999

    local best_pos =
        nil

    local best_screen_dist_sq =
        nil

    for key, inst in pairs(current) do
        if previous[key] == nil then
            local kind =
                FALLEN_HITFX_VFX_KIND(
                    inst
                )

            local allowed =
                kind == "bloodpart"
                and shot_age <= 1.00

            if allowed then
                local pos =
                    FALLEN_BT_VFX_POSITION(
                        inst
                    )

                if pos then
                    local inside, screen_dist_sq =
                        FALLEN_HITFX_FOV_CHECK_SHOT_VIEWS(
                            pos,
                            1.00
                        )

                    if inside
                        and screen_dist_sq ~= nil
                        and (
                            best_screen_dist_sq == nil
                            or screen_dist_sq < best_screen_dist_sq
                        )
                    then
                        best_screen_dist_sq =
                            screen_dist_sq

                        best_pos = {
                            X = pos.X,
                            Y = pos.Y,
                            Z = pos.Z,
                        }
                    end
                end
            end
        end
    end

    return best_pos
end


function FALLEN_HITFX_VFX_TICK()
    local enabled =
        S.hit_effect_enabled == true
        and FALLEN_BT_WEAPON_READY()

    if not enabled then
        if FALLEN_HITFX.vfx_runtime_active == true then
            FALLEN_HITFX.vfx_seen = {}
            FALLEN_HITFX.vfx_seen_init = false
            FALLEN_HITFX.vfx_prev_lmb = false
            FALLEN_HITFX.vfx_watch_until = 0
            FALLEN_HITFX.vfx_shot_time = nil
            FALLEN_HITFX.vfx_shot_views = {}
            FALLEN_HITFX.vfx_shot_view_last = 0
            FALLEN_HITFX.vfx_idle_scan_last = 0
            FALLEN_HITFX.vfx_scan_generation = nil
        end

        FALLEN_HITFX.vfx_runtime_active = false
        return
    end

    FALLEN_HITFX.vfx_runtime_active = true

    local now = tick()
    local lmb =
        (S.visible ~= true)
        and key_down(VK_LBUTTON) == true

    local watch_until =
        tonumber(
            FALLEN_HITFX.vfx_watch_until
        )
        or 0

    local tracer_needs_holes =
        S.bullet_tracer_enabled == true

    if not lmb
        and now >= watch_until
    then
        FALLEN_PLAYER_HIT_POLL(now, false, nil)
        if now
            - (
                tonumber(
                    FALLEN_HITFX.vfx_idle_scan_last
                )
                or 0
            )
            >= 0.50
        then
            local current, generation =
                FALLEN_BT_VFX_SCAN(
                    0.50,
                    tracer_needs_holes
                )

            FALLEN_HITFX.vfx_seen = current
            FALLEN_HITFX.vfx_seen_init = true
            FALLEN_HITFX.vfx_scan_generation = generation
            FALLEN_HITFX.vfx_idle_scan_last = now
        end

        FALLEN_HITFX.vfx_prev_lmb = false
        FALLEN_HITFX.vfx_shot_time = nil

        if #FALLEN_HITFX.vfx_shot_views > 0 then
            FALLEN_HITFX.vfx_shot_views = {}
        end

        FALLEN_HITFX.vfx_shot_view_last = 0
        return
    end

    if lmb
        and FALLEN_HITFX.vfx_prev_lmb ~= true
    then
        if FALLEN_HITFX.vfx_seen_init ~= true then
            local init_snap, init_gen = FALLEN_BT_VFX_SCAN(0.015, tracer_needs_holes)
            FALLEN_HITFX.vfx_seen = init_snap or {}
            FALLEN_HITFX.vfx_seen_init = true
            FALLEN_HITFX.vfx_scan_generation = init_gen
        end
        FALLEN_HITFX.vfx_shot_time = now
        FALLEN_HITFX.vfx_watch_until = now + 1.00
        FALLEN_HITFX_CAPTURE_SHOT_VIEW(true)

    elseif lmb then
        FALLEN_HITFX.vfx_shot_time = now
        FALLEN_HITFX.vfx_watch_until = now + 1.00
        FALLEN_HITFX_CAPTURE_SHOT_VIEW(false)
    end

    FALLEN_HITFX.vfx_prev_lmb = lmb

    FALLEN_PLAYER_HIT_POLL(now, true, FALLEN_BT_ORIGIN())

    local current, generation =
        FALLEN_BT_VFX_SCAN(
            0.040,
            tracer_needs_holes
        )

    if generation ~= nil
        and generation
            == FALLEN_HITFX.vfx_scan_generation
    then
        return
    end

    local previous =
        FALLEN_HITFX.vfx_seen
        or {}

    FALLEN_HITFX.vfx_scan_generation =
        generation

    FALLEN_HITFX.vfx_seen =
        current

    local shot_age =
        now
        - (
            tonumber(
                FALLEN_HITFX.vfx_shot_time
            )
            or now
        )

    local impact_pos =
        FALLEN_HITFX_FIND_NEW_IMPACT(
            previous,
            current,
            shot_age
        )

    if impact_pos then
        FALLEN_HITFX_ADD(
            impact_pos
        )
        A.last_hitfx_spawn = now
    end
end

function FALLEN_HITFX_WORLD_PIXEL_SIZE(hit, kind)
    if not hit then
        return 48
    end

    local base =
        hit._base
        or {
            X = hit.x,
            Y = hit.y,
            Z = hit.z,
        }

    hit._base = base
    base.X = hit.x
    base.Y = hit.y
    base.Z = hit.z

    local world_size = 4.0

    if kind == 1
        or kind == 4
        or kind == 5
        or kind == 6
        or kind == 7
    then
        world_size = 8.0

    elseif kind == 2 then
        world_size = 4.0

    elseif kind == 3 then
        world_size = 3.0
    end

    local offset =
        hit._offset
        or {
            X = hit.x,
            Y = hit.y + world_size,
            Z = hit.z,
        }

    hit._offset = offset
    offset.X = hit.x
    offset.Y = hit.y + world_size
    offset.Z = hit.z

    local a =
        FALLEN_BT_PROJECT(base)

    local b =
        FALLEN_BT_PROJECT(offset)

    if a and b then
        local dx =
            (b.X or 0)
            - (a.X or 0)

        local dy =
            (b.Y or 0)
            - (a.Y or 0)

        local px =
            math.sqrt(
                dx * dx
                + dy * dy
            )

        if kind == 1
            or kind == 4
            or kind == 5
            or kind == 6
            or kind == 7
        then
            return clamp(px, 34, 220)

        elseif kind == 2 then
            return clamp(px, 28, 170)

        else
            return clamp(px, 24, 145)
        end
    end

    if kind == 1
        or kind == 4
        or kind == 5
        or kind == 6
        or kind == 7
    then
        return 86

    elseif kind == 2 then
        return 64
    end

    return 58
end

function FALLEN_HITFX_DRAW_ONE(hit, age, life, kind)
    local base =
        hit._base
        or {
            X = hit.x,
            Y = hit.y,
            Z = hit.z,
        }

    hit._base = base
    base.X = hit.x
    base.Y = hit.y
    base.Z = hit.z

    local s =
        FALLEN_BT_PROJECT(base)

    if not s then
        return
    end

    local t =
        clamp(
            age / life,
            0,
            1
        )

    local alpha =
        1 - t

    -- Match fallen_ultimate's WORLD-space particle sizing instead of fixed
    -- screen pixels. Near hits render larger; far hits render smaller.
    kind = tonumber(kind) or FALLEN_HITFX_STYLE_INDEX()
    local size = FALLEN_HITFX_WORLD_PIXEL_SIZE(hit, kind)

    -- User scale for every hit effect. Default is intentionally smaller
    -- than the previous build.
    size =
        size
        * clamp(
            tonumber(S.hit_effect_size) or 0.65,
            0.25,
            1.50
        )

    FALLEN_HITFX_DRAW_FALLEN(
        kind,
        s.X,
        s.Y,
        size,
        t,
        alpha,
        { 1, 1, 1, 1 },
        hit.seed
    )
end

function FALLEN_HITFX_DRAW()
    if type(FALLEN_HITFX.items) ~= "table" then
        FALLEN_HITFX.items = {}
    end

    local now = tick()

    local kind = FALLEN_HITFX_STYLE_INDEX()
    local life = 1.0

    if kind == 1 then
        life = 0.55
    elseif kind == 2 then
        life = 1.0
    elseif kind == 3 then
        life = 1.0
    end

    for i = #FALLEN_HITFX.items, 1, -1 do
        local hit =
            FALLEN_HITFX.items[i]

        local age =
            now - (hit.created or now)

        if age > life
            or S.hit_effect_enabled ~= true
        then
            table.remove(
                FALLEN_HITFX.items,
                i
            )
        else
            FALLEN_HITFX_DRAW_ONE(
                hit,
                age,
                life,
                kind
            )
        end
    end
end

function FALLEN_HITFX_TICK()
    if _G.FallenMenuReady ~= true then
        return
    end

    FALLEN_HITFX_VFX_TICK()
    FALLEN_HITFX_DRAW()
end

hooks.on_render(function()
    local ok, err =
        pcall(
            FALLEN_BT_TICK
        )

    pcall(
        FALLEN_HITFX_TICK
    )

    if not ok then
        FALLEN_BT =
            FALLEN_BT
            or {}

        FALLEN_BT.last_error =
            tonumber(
                FALLEN_BT.last_error
            )
            or 0

        if tick() - FALLEN_BT.last_error > 2 then
            FALLEN_BT.last_error = tick()

            if type(warn) == "function" then
                warn(
                    SYS
                    .. "Bullet Tracer: "
                    .. tostring(err)
                )
            end
        end
    end
end)

-- =========================================================
-- Armor ESP
-- Ported from the user's supplied working Armor ESP.
-- Normal = closest-to-crosshair armor panel.
-- On Player = armor icons directly above every player.
-- =========================================================

FALLEN_ARMOR_MAP = {
["Armor_153"] = "Cloth Head Wrap",
["Armor_115"] = "Cloth Shirt",
["Armor_116"] = "Cloth Pants",
["Armor_156"] = "Cloth Handwraps",
["Armor_117"] = "Cloth Footwraps",
["Armor_124"] = "Wooden Chestplate",
["Armor_125"] = "Wooden Leggings",
["Armor_123"] = "Wooden Helmet",
["Armor_145"] = "Salvaged Helmet",
["Armor_146"] = "Salvaged Chestplate",
["Armor_147"] = "Salvaged Leggings",
["Armor_155"] = "Salvaged Gloves",
["Armor_148"] = "Military Helmet",
["Armor_149"] = "Military Chestplate",
["Armor_150"] = "Military Leggings",
["Armor_157"] = "Military Gloves",
["Armor_271"] = "Altyn Helmet",
["Armor_272"] = "Boris Chestplate",
["Armor_141"] = "Steel Helmet",
["Armor_142"] = "Steel Chestplate",
["Armor_143"] = "Steel Leggings",
["Armor_158"] = "Leather Gloves",
["Armor_113"] = "Shorts",
["Armor_59"] = "Hoodie",
["Armor_63"] = "Pants",
["Armor_60"] = "Hazmat Suit",
["Armor_111"] = "Boots",
["Armor_121"] = "Boots",
["Armor_112"] = "Collared Shirt",
["Armor_122"] = "Flannel Jacket",
["Armor_114"] = "Tank Top",
["Armor_159"] = "Wetsuit",
["Armor_154"] = "Baseball Cap",
["Armor_152"] = "Balaclava",
["Armor_223"] = "Bruno's Helmet",
["Armor_222"] = "Bruno's Chestplate",
["Armor_298"] = "Bone Armor",
["Salvaged_Backpack"] = "Salvaged Backpack"
}

FALLEN_ARMOR_ICON_URLS = {
["Bruno's Helmet"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175533"
},
["Bruno's Chestplate"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest/scale-to-width-down/100?cb=20250108175253"
},
["Altyn Helmet"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175818"
},
["Boris Chestplate"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest/scale-to-width-down/100?cb=20250108175533"
},
["Hoodie"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest/scale-to-width-down/100?cb=20250108171940"
},
["Pants"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/7c/Pants1.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/7c/Pants1.png/revision/latest?cb=20250108173612"
},
["Boots"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/5/59/Boots.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/5/59/Boots.png/revision/latest/scale-to-width-down/100?cb=20250108173821"
},
["Steel Helmet"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Steel_Helmet.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Steel_Helmet.png/revision/latest/scale-to-width-down/100?cb=20250108133300"
},
["Steel Chestplate"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Steelchest.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Steelchest.png/revision/latest/scale-to-width-down/100?cb=20250108174335"
},
["Steel Leggings"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Steellegs.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Steellegs.png/revision/latest/scale-to-width-down/100?cb=20250108174457"
},
["Military Gloves"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140"
},
["Military Helmet"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Militaryhelmet.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Militaryhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108174723"
},
["Military Chestplate"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Militarychest.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Militarychest.png/revision/latest/scale-to-width-down/100?cb=20250108174935"
},
["Military Leggings"] = {
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/70/Militarylegs.png/revision/latest?format=original",
"https://static.wikia.nocookie.net/fallen-survival-new/images/7/70/Militarylegs.png/revision/latest/scale-to-width-down/100?cb=20250108174723"
},
["Cloth Head Wrap"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Clothhelmet.png/revision/latest?format=original" },
["Cloth Shirt"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/8/8d/Clothshirt.png/revision/latest?format=original" },
["Cloth Pants"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/61/Clothpants.png/revision/latest?format=original" },
["Cloth Footwraps"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Clothboots.png/revision/latest?format=original" },
["Cloth Handwraps"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/98/Clothgloves.png/revision/latest?format=original" },
["Wooden Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/20/Woodhelm.png/revision/latest?format=original" },
["Wooden Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/8/87/Woodchest.png/revision/latest?format=original" },
["Wooden Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Woodleg.png/revision/latest?format=original" },
["Salvaged Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/46/Salvagedhelm.png/revision/latest?format=original" },
["Salvaged Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e2/Salvagedchest.png/revision/latest?format=original" },
["Salvaged Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/be/Salvagedlegs.png/revision/latest?format=original" },
["Salvaged Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest?format=original" },
["Leather Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Leathergloves.png/revision/latest?format=original" },
["Shorts"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/47/Pants.png/revision/latest?format=original" },
["Collared Shirt"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/ba/Collaredshirt.png/revision/latest?format=original" },
["Flannel Jacket"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Flanneljacket.png/revision/latest?format=original" },
["Tank Top"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2b/Tanktop.png/revision/latest?format=original" },
["Baseball Cap"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/91/Cap.png/revision/latest?format=original" },
["Balaclava"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2a/Balaclava.png/revision/latest?format=original" },
["Wetsuit"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/5f/Wetsuit.png/revision/latest?format=original" },
["Hazmat Suit"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Hazmat.png/revision/latest?format=original" },
["Bone Armor"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7d/Bonearmour.png/revision/latest?format=original" }
}

FALLEN_WEAPON_ICON_URLS = {
["Altyn Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175818" },
["Auto Turret"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f9/Auto_Turret_icon.png/revision/latest?cb=20151106062203" },
["Balaclava"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2a/Balaclava.png/revision/latest/scale-to-width-down/100?cb=20250108174723" },
["Bandage"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f8/Bandage_icon.png/revision/latest?cb=20151106061541" },
["Base Cabinet"] = { "https://static.wikia.nocookie.net/play-rust/images/5/57/Tool_Cupboard_icon.png/revision/latest?cb=20151106061824" },
["Baseball Cap"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/91/Cap.png/revision/latest/scale-to-width-down/100?cb=20250108174935" },
["Bear Trap"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-trap-bear-300x300.png" },
["Blueberry"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest/scale-to-width-down/100?cb=20250108163924" },
["Blueprint"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/98/Blueprint.png/revision/latest?cb=20250108011413" },
["Bone Armor"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7d/Bonearmour.png/revision/latest/scale-to-width-down/100?cb=20250108175533" },
["Bone Tool"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4e/Bone_Tool.png/revision/latest?cb=20250111164426" },
["Boots"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/59/Boots.png/revision/latest/scale-to-width-down/100?cb=20250108173821" },
["Boris Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest/scale-to-width-down/100?cb=20250108175533" },
["Boris Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175818" },
["Boris's Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest/scale-to-width-down/100?cb=20250108175533" },
["Boulder"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/21/Boulder.png/revision/latest?cb=20250407023615" },
["Bruno Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest/scale-to-width-down/100?cb=20250108175253" },
["Bruno Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175533" },
["Bruno's Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest/scale-to-width-down/100?cb=20250108175253" },
["Bruno's Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175533" },
["Cactus"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6b/Cactusflesh.png/revision/latest/scale-to-width-down/100?cb=20250108160111" },
["Chainsaw"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/cc/Chainsaw.png/revision/latest?cb=20250111164731" },
["Cloth Footwraps"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Clothboots.png/revision/latest/scale-to-width-down/100?cb=20250108173612" },
["Cloth Handwraps"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/98/Clothgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175253" },
["Cloth Head Wrap"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Clothhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Cloth Headwrap"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Clothhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Cloth Hoodie"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest/scale-to-width-down/100?cb=20250108171940" },
["Cloth Pants"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/61/Clothpants.png/revision/latest/scale-to-width-down/100?cb=20250108174207" },
["Cloth Shirt"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/8/8d/Clothshirt.png/revision/latest/scale-to-width-down/100?cb=20250108200247" },
["Collared Shirt"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/ba/Collaredshirt.png/revision/latest/scale-to-width-down/100?cb=20250108173822" },
["Corn"] = { "https://static.wikia.nocookie.net/play-rust/images/0/0a/Corn_icon.png/revision/latest?cb=20151106061809" },
["Crossbow"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/51/Crossbow_.png/revision/latest/scale-to-width-down/180?cb=20250108154725" },
["Dynamite Bundle"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b3/Dynamite_Bundle.png/revision/latest?cb=20250112104649" },
["Dynamite Stick"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/20/Dynamite_Stick.png/revision/latest?cb=20250112104836" },
["Flannel Jacket"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Flanneljacket.png/revision/latest/scale-to-width-down/100?cb=20250108174334" },
["Garage Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a6/Garage_Door.png/revision/latest?cb=20250111213531" },
["Hammer"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/8/81/Hammer.png/revision/latest?cb=20250108004728" },
["Hard Hat"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4e/Hardhat.png/revision/latest/scale-to-width-down/100?cb=20250108174723" },
["Hazmat Suit"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Hazmat.png/revision/latest?cb=20250108173611" },
["Hemp"] = { "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314" },
["Hemp Fiber"] = { "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314" },
["Hoodie"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest/scale-to-width-down/100?cb=20250108171940" },
["Iron Shard Hatchet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d7/Iron_Shard_Hatchet.png/revision/latest?cb=20250111164603" },
["Iron Shard Pickaxe"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d0/Iron_Shard_Pickaxe.png/revision/latest?cb=20250111164539" },
["Landmine"] = { "https://www.corrosionhour.com/wp-content/uploads/2022/04/rust-trap-landmine-homemade-300x300.png" },
["Large Battery"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-large-300x300.png" },
["Large Box"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-large-300x300.png" },
["Large Medkit"] = { "https://static.wikia.nocookie.net/play-rust/images/9/99/Large_Medkit_icon.png/revision/latest?cb=20151106054425" },
["Leather Boots"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Leatherboots.png/revision/latest/scale-to-width-down/100?cb=20250108174207" },
["Leather Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Leathergloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Leather Pants"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Leatherpants.png/revision/latest/scale-to-width-down/100?cb=20250108173822" },
["Leather Poncho"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/ba/Leatherponcho.png/revision/latest/scale-to-width-down/100?cb=20250108173822" },
["Leather Shirt"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/0/0a/Leathertunic.png/revision/latest/scale-to-width-down/100?cb=20250108174207" },
["Leather_Pants"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Leatherpants.png/revision/latest/scale-to-width-down/100?cb=20250108173822" },
["Lemon"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png/revision/latest/scale-to-width-down/100?cb=20250108163730" },
["Machete"] = { "https://static.wikia.nocookie.net/play-rust/images/3/34/Machete_icon.png/revision/latest?cb=20151106060741" },
["Medium Battery"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-medium-300x300.png" },
["Metal"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Metal Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/cd/Metal_Door.png/revision/latest?cb=20250112101940" },
["Metal Double Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e5/Metal_Double_Door.png/revision/latest?cb=20250111213501" },
["Metal Node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Metal Ore"] = { "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png/revision/latest?cb=20151106060814" },
["MetalNode"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Metal_Node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Military AA12"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/57/Military_AA12.png/revision/latest/scale-to-width-down/180?cb=20250109110407" },
["Military Backpack"] = { "https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-largebackpack-300x300.png" },
["Military Barret"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Military_Barrett_.png/revision/latest/scale-to-width-down/180?cb=20250108155608" },
["Military Barrett"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Military_Barrett_.png/revision/latest/scale-to-width-down/180?cb=20250108155608" },
["Military Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Militarychest.png/revision/latest/scale-to-width-down/100?cb=20250108174935" },
["Military Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Military Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Militaryhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108174723" },
["Military Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/70/Militarylegs.png/revision/latest/scale-to-width-down/100?cb=20250108174723" },
["Military M39"] = { "https://static.wikia.nocookie.net/play-rust/images/3/36/M39_Rifle_icon.png/revision/latest?cb=20190420225317" },
["Military M4A1"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b3/Military_M4A1.png/revision/latest/scale-to-width-down/180?cb=20250108152536" },
["Military MP7"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/69/Military_MP7_.png/revision/latest/scale-to-width-down/180?cb=20250108153052" },
["Military PKM"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a6/Military_PKM.png/revision/latest/scale-to-width-down/180?cb=20250108152201" },
["Military USP"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c8/Military_USP_.png/revision/latest/scale-to-width-down/180?cb=20250108155646" },
["Mining Drill"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f0/Mining_Drill.png/revision/latest?cb=20250111164710" },
["Nail Gun"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650" },
["Nailgun"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650" },
["Pants"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7c/Pants1.png/revision/latest?cb=20250108173612" },
["Phosphate"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Pumpkin"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png/revision/latest/scale-to-width-down/100?cb=20250108163605" },
["Pumpkin Launcher"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b1/Pumpkin_Launcher_.png/revision/latest?cb=20250108161011" },
["Raspberry"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest/scale-to-width-down/100?cb=20250108163842" },
["Salvaged AK4"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/ab/Fallen_-_Ak47.png/revision/latest/scale-to-width-down/180?cb=20250107194018" },
["Salvaged AK47"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/ab/Fallen_-_Ak47.png/revision/latest/scale-to-width-down/180?cb=20250107194018" },
["Salvaged AK74u"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a5/Salvaged_AK74U_.png/revision/latest/scale-to-width-down/180?cb=20250108153258" },
["Salvaged Backpack"] = { "https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-smallbackpack-300x300.png" },
["Salvaged Break Action"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/7/78/Salvaged_Break_Action.png/revision/latest/scale-to-width-down/180?cb=20250109110155" },
["Salvaged Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e2/Salvagedchest.png/revision/latest/scale-to-width-down/100?cb=20250108174457" },
["Salvaged Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Salvaged Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/46/Salvagedhelm.png/revision/latest/scale-to-width-down/100?cb=20250108174457" },
["Salvaged Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/b/be/Salvagedlegs.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Salvaged M14"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/55/Salvaged_M14_.png/revision/latest/scale-to-width-down/180?cb=20250108155717" },
["Salvaged Metal Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d4/Salvaged_Metal_Door.png/revision/latest?cb=20250111213231" },
["Salvaged P250"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/1/1c/Salvaged_P250.png/revision/latest/scale-to-width-down/180?cb=20250108155928" },
["Salvaged Pipe Rifle"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/50/Pipe_Rifle.png/revision/latest/scale-to-width-down/180?cb=20250109111303" },
["Salvaged Pump Action"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/0/0a/Salvaged_Pump_Action.png/revision/latest/scale-to-width-down/180?cb=20250109110837" },
["Salvaged Python"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2d/Salvaged_Python_.png/revision/latest/scale-to-width-down/180?cb=20250108155754" },
["Salvaged RPG"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/1/11/Salvaged_RPG_.png/revision/latest?cb=20250108161113" },
["Salvaged SMG"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d4/Salvaged_SMG_.png/revision/latest/scale-to-width-down/180?cb=20250108153138" },
["Salvaged Shotgun"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a0/Salvaged_Shotgun_.png/revision/latest/scale-to-width-down/180?cb=20250108154605" },
["Salvaged Skorpion"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Salvaged_Skorpion_.png/revision/latest/scale-to-width-down/180?cb=20250108153325" },
["Salvaged Sniper"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/56/Salvaged_Sniper.png/revision/latest/scale-to-width-down/180?cb=20250302204446" },
["Shorts"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/47/Pants.png/revision/latest/scale-to-width-down/100?cb=20250108174206" },
["Shotgun Turret"] = { "https://static.wikia.nocookie.net/play-rust/images/6/6c/Shotgun_Trap_icon.png/revision/latest/scale-to-width-down/268?cb=20170721103159" },
["Sleeping Bag"] = { "https://static.wikia.nocookie.net/play-rust/images/b/be/Sleeping_Bag_icon.png/revision/latest?cb=20160211200428" },
["Small Battery"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-small-300x300.png" },
["Small Box"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-300x300.png" },
["Small Medkit"] = { "https://static.wikia.nocookie.net/play-rust/images/9/99/Medical_Syringe_icon.png/revision/latest?cb=20151106061059" },
["Steel Axe"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/c/ce/Steel_Axe.png/revision/latest?cb=20250111164646" },
["Steel Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Steelchest.png/revision/latest/scale-to-width-down/100?cb=20250108174335" },
["Steel Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/61/Steel_Door.png/revision/latest?cb=20250112102424" },
["Steel Double Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/e/ec/Steel_Double_Door.png/revision/latest?cb=20250111213604" },
["Steel Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Steel_Helmet.png/revision/latest/scale-to-width-down/100?cb=20250108133300" },
["Steel Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Steellegs.png/revision/latest/scale-to-width-down/100?cb=20250108174457" },
["Steel Pickaxe"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d1/Steel_Pickaxe.png/revision/latest?cb=20250111164626" },
["Stone"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Stone Hatchet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Stone_Hatchet.png/revision/latest?cb=20250111164512" },
["Stone Node"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Stone Ore"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Stone Pickaxe"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/4/40/Stone_Pickaxe.png/revision/latest?cb=20250111164447" },
["Stone Spear"] = { "https://static.wikia.nocookie.net/play-rust/images/0/0a/Stone_Spear_icon.png/revision/latest?cb=20151106061726" },
["StoneNode"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Stone_Node"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Stones"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["Storage Cabinet"] = { "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-coffin-storage-300x300.png" },
["Sulfur"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Sulfur Node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Sulfur Ore"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["SulfurNode"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Sulfur_Node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["Tactical Gloves"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140" },
["Tank Top"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2b/Tanktop.png/revision/latest/scale-to-width-down/100?cb=20250108173612" },
["Timed Charge"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Timed_Charge.png/revision/latest?cb=20250112104716" },
["Tomato"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png/revision/latest/scale-to-width-down/100?cb=20250108164012" },
["Trap Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Trap_Door.png/revision/latest?cb=20250112102923" },
["Tree"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551" },
["Tree Large"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551" },
["Tree Medium"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551" },
["Tree Small"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551" },
["Tree XL"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551" },
["Wetsuit"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/5/5f/Wetsuit.png/revision/latest?cb=20250108175934" },
["Windmill"] = { "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wind_Turbine_icon.png/revision/latest/scale-to-width-down/1000?cb=20151106061147" },
["Wire Cutters"] = { "https://static.wikia.nocookie.net/play-rust/images/e/e0/Wire_Tool_icon.png/revision/latest?cb=20230420081635" },
["Wooden Bow"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/1/13/Wooden_Bow_.png/revision/latest/scale-to-width-down/180?cb=20250108154800" },
["Wooden Chestplate"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/8/87/Woodchest.png/revision/latest/scale-to-width-down/100?cb=20250108174335" },
["Wooden Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2c/Wooden_Door.png/revision/latest?cb=20250111212634" },
["Wooden Double Door"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Wooden_Double_Door.png/revision/latest?cb=20250112101523" },
["Wooden Helmet"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/2/20/Woodhelm.png/revision/latest/scale-to-width-down/100?cb=20250108174335" },
["Wooden Leggings"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Woodleg.png/revision/latest/scale-to-width-down/100?cb=20250108174456" },
["Wooden Spear"] = { "https://static.wikia.nocookie.net/fallen-survival-new/images/1/17/Wooden_Spear.png/revision/latest?cb=20250407032830" },
["Wool"] = { "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314" },
["metal_node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
["stone_node"] = { "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145" },
["sulfur_node"] = { "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904" },
}

FALLEN_WEAPON_ICON_ALIASES = {
["AK47"] = "Salvaged AK47",
["AK74u"] = "Salvaged AK74u",
["M4A1"] = "Military M4A1",
["M4"] = "Military M4A1",
["P250"] = "Salvaged P250",
["Python"] = "Salvaged Python",
["SMG"] = "Salvaged SMG",
["M14"] = "Salvaged M14",
["RPG"] = "Salvaged RPG",
["Sniper"] = "Salvaged Sniper",
["Skorpion"] = "Salvaged Skorpion",
["Shotgun"] = "Salvaged Shotgun",
["Pump Action"] = "Salvaged Pump Action",
["Pipe Rifle"] = "Salvaged Pipe Rifle",
["Double Barrel"] = "Salvaged Double Barrel",
["Crossbow"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/51/Crossbow_.png/revision/latest/scale-to-width-down/180?cb=20250108154725",
["Bow"] = "Wooden Bow",
["Nailgun"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650",
["Nail Gun"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650",
}

FALLEN_WEAPON_ITEMS = {
["Blade"] = true,
["Blueberries"] = true,
["Cactus Flesh"] = true,
["Cactus flesh"] = true,
["Cactusflesh"] = true,
["Chocolate Bar"] = true,
["Circuit Board"] = true,
["Circuit Boards"] = true,
["Circuit board"] = true,
["Copper Cogs"] = true,
["Duct Tape"] = true,
["Fish Can"] = true,
["Glue"] = true,
["Ligther"] = true,
["Metal Plating"] = true,
["Metal Scraps"] = true,
["Milk"] = true,
["Pink Card"] = true,
["Pink Keycard"] = true,
["Pipe"] = true,
["Pistol Receiver"] = true,
["Power Cell"] = true,
["Power cell"] = true,
["Purple Card"] = true,
["Purple Keycard"] = true,
["Raspberries"] = true,
["Red Card"] = true,
["Red Keycard"] = true,
["Rifle Receiver"] = true,
["Rope"] = true,
["SMG Receiver"] = true,
["SMG receiver"] = true,
["Semi Receiver"] = true,
["Spring"] = true,
["Tape"] = true,
["Tarp"] = true,
["Thread"] = true,
["Yellow Card"] = true,
["Yellow Keycard"] = true,
["lighter"] = true,
["Altyn Helmet"] = true,
["Auto Turret"] = true,
["Balaclava"] = true,
["Bandage"] = true,
["Base Cabinet"] = true,
["Baseball Cap"] = true,
["Bear Trap"] = true,
["Blueberry"] = true,
["Blueprint"] = true,
["Bone Armor"] = true,
["Bone Tool"] = true,
["Boots"] = true,
["Boris Chestplate"] = true,
["Boris Helmet"] = true,
["Boris's Chestplate"] = true,
["Boulder"] = true,
["Bruno Chestplate"] = true,
["Bruno Helmet"] = true,
["Bruno's Chestplate"] = true,
["Bruno's Helmet"] = true,
["Bruno's M4A1"] = true,
["Cactus"] = true,
["Chainsaw"] = true,
["Cloth Footwraps"] = true,
["Cloth Handwraps"] = true,
["Cloth Head Wrap"] = true,
["Cloth Headwrap"] = true,
["Cloth Hoodie"] = true,
["Cloth Pants"] = true,
["Cloth Shirt"] = true,
["Collared Shirt"] = true,
["Corn"] = true,
["Crossbow"] = true,
["Dynamite Bundle"] = true,
["Dynamite Stick"] = true,
["Flannel Jacket"] = true,
["Garage Door"] = true,
["Halloween Scythe"] = true,
["Hammer"] = true,
["Hard Hat"] = true,
["Hazmat Suit"] = true,
["Hemp"] = true,
["Hemp Fiber"] = true,
["Hoodie"] = true,
["Iron Shard Hatchet"] = true,
["Iron Shard Pickaxe"] = true,
["Landmine"] = true,
["Large Battery"] = true,
["Large Box"] = true,
["Large Medkit"] = true,
["Leather Boots"] = true,
["Leather Gloves"] = true,
["Leather Pants"] = true,
["Leather Poncho"] = true,
["Leather Shirt"] = true,
["Leather_Pants"] = true,
["Lemon"] = true,
["Lighter"] = true,
["Machete"] = true,
["Medium Battery"] = true,
["Metal"] = true,
["Metal Door"] = true,
["Metal Double Door"] = true,
["Metal Node"] = true,
["Metal Ore"] = true,
["MetalNode"] = true,
["Metal_Node"] = true,
["Military AA12"] = true,
["Military Backpack"] = true,
["Military Barret"] = true,
["Military Barrett"] = true,
["Military Chestplate"] = true,
["Military Gloves"] = true,
["Military Grenade Launcher"] = true,
["Military Helmet"] = true,
["Military Leggings"] = true,
["Military M39"] = true,
["Military M4A1"] = true,
["Military MP7"] = true,
["Military PKM"] = true,
["Military USP"] = true,
["Mining Drill"] = true,
["Nail Gun"] = true,
["Nailgun"] = true,
["Pants"] = true,
["Phosphate"] = true,
["Pumpkin"] = true,
["Pumpkin Launcher"] = true,
["Raspberry"] = true,
["Salvaged AK4"] = true,
["Salvaged AK47"] = true,
["Salvaged AK74u"] = true,
["Salvaged Backpack"] = true,
["Salvaged Break Action"] = true,
["Salvaged Chestplate"] = true,
["Salvaged Double Barrel"] = true,
["Salvaged Gloves"] = true,
["Salvaged Grenade Launcher"] = true,
["Salvaged Helmet"] = true,
["Salvaged Leggings"] = true,
["Salvaged M14"] = true,
["Salvaged Metal Door"] = true,
["Salvaged P250"] = true,
["Salvaged Pipe Rifle"] = true,
["Salvaged Pump Action"] = true,
["Salvaged Python"] = true,
["Salvaged RPG"] = true,
["Salvaged SMG"] = true,
["Salvaged Shotgun"] = true,
["Salvaged Shovel"] = true,
["Salvaged Skorpion"] = true,
["Salvaged Sniper"] = true,
["Saw Bat"] = true,
["Shorts"] = true,
["Shotgun Turret"] = true,
["Sleeping Bag"] = true,
["Small Battery"] = true,
["Small Box"] = true,
["Small Medkit"] = true,
["Steel Axe"] = true,
["Steel Chestplate"] = true,
["Steel Door"] = true,
["Steel Double Door"] = true,
["Steel Helmet"] = true,
["Steel Leggings"] = true,
["Steel Pickaxe"] = true,
["Steel Shovel"] = true,
["Stone"] = true,
["Stone Hatchet"] = true,
["Stone Node"] = true,
["Stone Ore"] = true,
["Stone Pickaxe"] = true,
["Stone Spear"] = true,
["StoneNode"] = true,
["Stone_Node"] = true,
["Stones"] = true,
["Storage Cabinet"] = true,
["Sulfur"] = true,
["Sulfur Node"] = true,
["Sulfur Ore"] = true,
["SulfurNode"] = true,
["Sulfur_Node"] = true,
["Tactical Gloves"] = true,
["Tank Top"] = true,
["Timed Charge"] = true,
["Tomato"] = true,
["Trap Door"] = true,
["Tree"] = true,
["Tree Large"] = true,
["Tree Medium"] = true,
["Tree Small"] = true,
["Tree XL"] = true,
["Wetsuit"] = true,
["Windmill"] = true,
["Wire Cutters"] = true,
["Wooden Bow"] = true,
["Wooden Chestplate"] = true,
["Wooden Door"] = true,
["Wooden Double Door"] = true,
["Wooden Helmet"] = true,
["Wooden Leggings"] = true,
["Wooden Spear"] = true,
["Wool"] = true,
["metal_node"] = true,
["stone_node"] = true,
["sulfur_node"] = true,
}

FALLEN_WEAPON_DIRECT_ICON_URLS = {
["Yellow Card"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/db/Yellow_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164239&format=png",
["Yellow Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/db/Yellow_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164239&format=png",
["Thread"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/0e/Thread.png/revision/latest?format=original",
["Tarp"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4d/Tarp.png/revision/latest?format=original",
["Tape"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/06/Tape.png/revision/latest?format=original",
["Spring"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/cf/Spring.png/revision/latest?format=original",
["Semi Receiver"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2d/Semi_Receiver.png/revision/latest?format=original",
["SMG receiver"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/94/SMG_Receiver.png/revision/latest?format=original",
["SMG Receiver"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/94/SMG_Receiver.png/revision/latest?format=original",
["Rope"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b2/Rope.png/revision/latest?format=original",
["Rifle Receiver"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/8/80/Rifle_Receiver1.png/revision/latest?format=original",
["Red Card"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Red_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164415&format=png",
["Red Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Red_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164415&format=png",
["Raspberries"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest/scale-to-width-down/100?cb=20250108163842",
["Purple Card"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/18/Purple_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164311&format=png",
["Purple Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/18/Purple_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164311&format=png",
["Power cell"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/09/Power_Cell.png/revision/latest?format=original",
["Power Cell"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/09/Power_Cell.png/revision/latest?format=original",
["Pistol Receiver"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Pistol_Receiver.png/revision/latest?format=original",
["Pipe"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6e/Pipe.png/revision/latest?format=original",
["Pink Card"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/19/Pink_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164341&format=png",
["Pink Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/19/Pink_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164341&format=png",
["Milk"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4d/Milk.png/revision/latest?format=original",
["Metal Scraps"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/16/Metal_Scraps.png/revision/latest?format=original",
["Metal Plating"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/5c/Metal_Plating.png/revision/latest?format=original",
["Glue"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e7/Glue.png/revision/latest?format=original",
["Fish Can"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Fish_Can.png/revision/latest?format=original",
["Duct Tape"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/06/Tape.png/revision/latest?format=original",
["Copper Cogs"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c4/Copper_Cogs.png/revision/latest?format=original",
["Circuit board"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Circuit_Boards.png/revision/latest?format=original",
["Circuit Boards"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Circuit_Boards.png/revision/latest?format=original",
["Chocolate Bar"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/28/Chocolate_Bar.png/revision/latest?format=original",
["Cactus flesh"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6b/Cactusflesh.png/revision/latest/scale-to-width-down/100?cb=20250108160111",
["Blueberries"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest/scale-to-width-down/100?cb=20250108163924",
["Blade"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6e/Blade.png/revision/latest?format=original",
["Lighter"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c4/Lighter.png/revision/latest/scale-to-width-down/55?cb=20250407023539",
["Altyn Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175818",
["Auto Turret"] = "https://static.wikia.nocookie.net/play-rust/images/f/f9/Auto_Turret_icon.png/revision/latest?cb=20151106062203",
["Balaclava"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2a/Balaclava.png/revision/latest/scale-to-width-down/100?cb=20250108174723",
["Bandage"] = "https://static.wikia.nocookie.net/play-rust/images/f/f8/Bandage_icon.png/revision/latest?cb=20151106061541",
["Base Cabinet"] = "https://static.wikia.nocookie.net/play-rust/images/5/57/Tool_Cupboard_icon.png/revision/latest?cb=20151106061824",
["Baseball Cap"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/91/Cap.png/revision/latest/scale-to-width-down/100?cb=20250108174935",
["Bear Trap"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-trap-bear-300x300.png",
["Blueberry"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Blueberries.png/revision/latest/scale-to-width-down/100?cb=20250108163924",
["Blueprint"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/98/Blueprint.png/revision/latest?cb=20250108011413",
["Bone Armor"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7d/Bonearmour.png/revision/latest/scale-to-width-down/100?cb=20250108175533",
["Bone Tool"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4e/Bone_Tool.png/revision/latest?cb=20250111164426",
["Boots"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/59/Boots.png/revision/latest/scale-to-width-down/100?cb=20250108173821",
["Boris Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest/scale-to-width-down/100?cb=20250108175533",
["Boris Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7f/Borishelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175818",
["Boris's Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/fb/Borischest.png/revision/latest/scale-to-width-down/100?cb=20250108175533",
["Boulder"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/21/Boulder.png/revision/latest?cb=20250407023615",
["Bruno Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest/scale-to-width-down/100?cb=20250108175253",
["Bruno Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175533",
["Bruno's Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Brunochest.png/revision/latest/scale-to-width-down/100?cb=20250108175253",
["Bruno's Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Brunohelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175533",
["Cactus"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6b/Cactusflesh.png/revision/latest/scale-to-width-down/100?cb=20250108160111",
["Chainsaw"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/cc/Chainsaw.png/revision/latest?cb=20250111164731",
["Cloth Footwraps"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Clothboots.png/revision/latest/scale-to-width-down/100?cb=20250108173612",
["Cloth Handwraps"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/98/Clothgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175253",
["Cloth Head Wrap"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Clothhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Cloth Headwrap"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Clothhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Cloth Hoodie"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest/scale-to-width-down/100?cb=20250108171940",
["Cloth Pants"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/61/Clothpants.png/revision/latest/scale-to-width-down/100?cb=20250108174207",
["Cloth Shirt"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/8/8d/Clothshirt.png/revision/latest/scale-to-width-down/100?cb=20250108200247",
["Collared Shirt"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/ba/Collaredshirt.png/revision/latest/scale-to-width-down/100?cb=20250108173822",
["Corn"] = "https://static.wikia.nocookie.net/play-rust/images/0/0a/Corn_icon.png/revision/latest?cb=20151106061809",
["Crossbow"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/51/Crossbow_.png/revision/latest/scale-to-width-down/180?cb=20250108154725",
["Dynamite Bundle"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b3/Dynamite_Bundle.png/revision/latest?cb=20250112104649",
["Dynamite Stick"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/20/Dynamite_Stick.png/revision/latest?cb=20250112104836",
["Flannel Jacket"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Flanneljacket.png/revision/latest/scale-to-width-down/100?cb=20250108174334",
["Garage Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a6/Garage_Door.png/revision/latest?cb=20250111213531",
["Hammer"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/8/81/Hammer.png/revision/latest?cb=20250108004728",
["Hard Hat"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/4e/Hardhat.png/revision/latest/scale-to-width-down/100?cb=20250108174723",
["Hazmat Suit"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Hazmat.png/revision/latest?cb=20250108173611",
["Hemp"] = "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314",
["Hemp Fiber"] = "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314",
["Hoodie"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/95/Hoodie.png/revision/latest/scale-to-width-down/100?cb=20250108171940",
["Iron Shard Hatchet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d7/Iron_Shard_Hatchet.png/revision/latest?cb=20250111164603",
["Iron Shard Pickaxe"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d0/Iron_Shard_Pickaxe.png/revision/latest?cb=20250111164539",
["Landmine"] = "https://www.corrosionhour.com/wp-content/uploads/2022/04/rust-trap-landmine-homemade-300x300.png",
["Large Battery"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-large-300x300.png",
["Large Box"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-large-300x300.png",
["Large Medkit"] = "https://static.wikia.nocookie.net/play-rust/images/9/99/Large_Medkit_icon.png/revision/latest?cb=20151106054425",
["Leather Boots"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Leatherboots.png/revision/latest/scale-to-width-down/100?cb=20250108174207",
["Leather Gloves"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/62/Leathergloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Leather Pants"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Leatherpants.png/revision/latest/scale-to-width-down/100?cb=20250108173822",
["Leather Poncho"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/ba/Leatherponcho.png/revision/latest/scale-to-width-down/100?cb=20250108173822",
["Leather Shirt"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/0a/Leathertunic.png/revision/latest/scale-to-width-down/100?cb=20250108174207",
["Leather_Pants"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Leatherpants.png/revision/latest/scale-to-width-down/100?cb=20250108173822",
["Lemon"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/3/35/Lemon.png/revision/latest/scale-to-width-down/100?cb=20250108163730",
["Machete"] = "https://static.wikia.nocookie.net/play-rust/images/3/34/Machete_icon.png/revision/latest?cb=20151106060741",
["Medium Battery"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-medium-300x300.png",
["Metal"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Metal Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/cd/Metal_Door.png/revision/latest?cb=20250112101940",
["Metal Double Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e5/Metal_Double_Door.png/revision/latest?cb=20250111213501",
["Metal Node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Metal Ore"] = "https://static.wikia.nocookie.net/play-rust/images/0/0a/Metal_Ore_icon.png/revision/latest?cb=20151106060814",
["MetalNode"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Metal_Node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Military AA12"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/57/Military_AA12.png/revision/latest/scale-to-width-down/180?cb=20250109110407",
["Military Backpack"] = "https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-largebackpack-300x300.png",
["Military Barret"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Military_Barrett_.png/revision/latest/scale-to-width-down/180?cb=20250108155608",
["Military Barrett"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/26/Military_Barrett_.png/revision/latest/scale-to-width-down/180?cb=20250108155608",
["Military Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Militarychest.png/revision/latest/scale-to-width-down/100?cb=20250108174935",
["Military Gloves"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Military Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Militaryhelmet.png/revision/latest/scale-to-width-down/100?cb=20250108174723",
["Military Leggings"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/70/Militarylegs.png/revision/latest/scale-to-width-down/100?cb=20250108174723",
["Military M39"] = "https://static.wikia.nocookie.net/play-rust/images/3/36/M39_Rifle_icon.png/revision/latest?cb=20190420225317",
["Military M4A1"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b3/Military_M4A1.png/revision/latest/scale-to-width-down/180?cb=20250108152536",
["Military MP7"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/69/Military_MP7_.png/revision/latest/scale-to-width-down/180?cb=20250108153052",
["Military PKM"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a6/Military_PKM.png/revision/latest/scale-to-width-down/180?cb=20250108152201",
["Military USP"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c8/Military_USP_.png/revision/latest/scale-to-width-down/180?cb=20250108155646",
["Mining Drill"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f0/Mining_Drill.png/revision/latest?cb=20250111164710",
["Nail Gun"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650",
["Nailgun"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/68/Nail_Gun_.png/revision/latest/scale-to-width-down/180?cb=20250108154650",
["Pants"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7c/Pants1.png/revision/latest?cb=20250108173612",
["Phosphate"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Pumpkin"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/64/Pumpkin.png/revision/latest/scale-to-width-down/100?cb=20250108163605",
["Pumpkin Launcher"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/b1/Pumpkin_Launcher_.png/revision/latest?cb=20250108161011",
["Raspberry"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/7e/Raspberries.png/revision/latest/scale-to-width-down/100?cb=20250108163842",
["Salvaged AK4"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/ab/Fallen_-_Ak47.png/revision/latest/scale-to-width-down/180?cb=20250107194018",
["Salvaged AK47"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/ab/Fallen_-_Ak47.png/revision/latest/scale-to-width-down/180?cb=20250107194018",
["Salvaged AK74u"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a5/Salvaged_AK74U_.png/revision/latest/scale-to-width-down/180?cb=20250108153258",
["Salvaged Backpack"] = "https://www.corrosionhour.com/wp-content/uploads/2024/01/rust-smallbackpack-300x300.png",
["Salvaged Break Action"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/7/78/Salvaged_Break_Action.png/revision/latest/scale-to-width-down/180?cb=20250109110155",
["Salvaged Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e2/Salvagedchest.png/revision/latest/scale-to-width-down/100?cb=20250108174457",
["Salvaged Gloves"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Salvaged Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/46/Salvagedhelm.png/revision/latest/scale-to-width-down/100?cb=20250108174457",
["Salvaged Leggings"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/b/be/Salvagedlegs.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Salvaged M14"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/55/Salvaged_M14_.png/revision/latest/scale-to-width-down/180?cb=20250108155717",
["Salvaged Metal Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d4/Salvaged_Metal_Door.png/revision/latest?cb=20250111213231",
["Salvaged P250"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/1c/Salvaged_P250.png/revision/latest/scale-to-width-down/180?cb=20250108155928",
["Salvaged Pipe Rifle"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/50/Pipe_Rifle.png/revision/latest/scale-to-width-down/180?cb=20250109111303",
["Salvaged Pump Action"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/0a/Salvaged_Pump_Action.png/revision/latest/scale-to-width-down/180?cb=20250109110837",
["Salvaged Python"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2d/Salvaged_Python_.png/revision/latest/scale-to-width-down/180?cb=20250108155754",
["Salvaged RPG"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/11/Salvaged_RPG_.png/revision/latest?cb=20250108161113",
["Salvaged SMG"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d4/Salvaged_SMG_.png/revision/latest/scale-to-width-down/180?cb=20250108153138",
["Salvaged Shotgun"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a0/Salvaged_Shotgun_.png/revision/latest/scale-to-width-down/180?cb=20250108154605",
["Salvaged Skorpion"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/c6/Salvaged_Skorpion_.png/revision/latest/scale-to-width-down/180?cb=20250108153325",
["Salvaged Sniper"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/56/Salvaged_Sniper.png/revision/latest/scale-to-width-down/180?cb=20250302204446",
["Shorts"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/47/Pants.png/revision/latest/scale-to-width-down/100?cb=20250108174206",
["Shotgun Turret"] = "https://static.wikia.nocookie.net/play-rust/images/6/6c/Shotgun_Trap_icon.png/revision/latest/scale-to-width-down/268?cb=20170721103159",
["Sleeping Bag"] = "https://static.wikia.nocookie.net/play-rust/images/b/be/Sleeping_Bag_icon.png/revision/latest?cb=20160211200428",
["Small Battery"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-electric-battery-rechargable-small-300x300.png",
["Small Box"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-box-wooden-300x300.png",
["Small Medkit"] = "https://static.wikia.nocookie.net/play-rust/images/9/99/Medical_Syringe_icon.png/revision/latest?cb=20151106061059",
["Steel Axe"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/c/ce/Steel_Axe.png/revision/latest?cb=20250111164646",
["Steel Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/3/3b/Steelchest.png/revision/latest/scale-to-width-down/100?cb=20250108174335",
["Steel Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/61/Steel_Door.png/revision/latest?cb=20250112102424",
["Steel Double Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/ec/Steel_Double_Door.png/revision/latest?cb=20250111213604",
["Steel Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/49/Steel_Helmet.png/revision/latest/scale-to-width-down/100?cb=20250108133300",
["Steel Leggings"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Steellegs.png/revision/latest/scale-to-width-down/100?cb=20250108174457",
["Steel Pickaxe"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d1/Steel_Pickaxe.png/revision/latest?cb=20250111164626",
["Stone"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Stone Hatchet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/d6/Stone_Hatchet.png/revision/latest?cb=20250111164512",
["Stone Node"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Stone Ore"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Stone Pickaxe"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/4/40/Stone_Pickaxe.png/revision/latest?cb=20250111164447",
["Stone Spear"] = "https://static.wikia.nocookie.net/play-rust/images/0/0a/Stone_Spear_icon.png/revision/latest?cb=20151106061726",
["StoneNode"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Stone_Node"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Stones"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["Storage Cabinet"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-coffin-storage-300x300.png",
["Sulfur"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Sulfur Node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Sulfur Ore"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["SulfurNode"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Sulfur_Node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Tactical Gloves"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/a8/Salvagedgloves.png/revision/latest/scale-to-width-down/100?cb=20250108175140",
["Tank Top"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2b/Tanktop.png/revision/latest/scale-to-width-down/100?cb=20250108173612",
["Timed Charge"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Timed_Charge.png/revision/latest?cb=20250112104716",
["Tomato"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9d/Tomato.png/revision/latest/scale-to-width-down/100?cb=20250108164012",
["Trap Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/9/9f/Trap_Door.png/revision/latest?cb=20250112102923",
["Tree"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551",
["Tree Large"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551",
["Tree Medium"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551",
["Tree Small"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551",
["Tree XL"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wood_icon.png/revision/latest?cb=20151106061551",
["Wetsuit"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/5/5f/Wetsuit.png/revision/latest?cb=20250108175934",
["Windmill"] = "https://static.wikia.nocookie.net/play-rust/images/f/f2/Wind_Turbine_icon.png/revision/latest/scale-to-width-down/1000?cb=20151106061147",
["Wire Cutters"] = "https://static.wikia.nocookie.net/play-rust/images/e/e0/Wire_Tool_icon.png/revision/latest?cb=20230420081635",
["Wooden Bow"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/13/Wooden_Bow_.png/revision/latest/scale-to-width-down/180?cb=20250108154800",
["Wooden Chestplate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/8/87/Woodchest.png/revision/latest/scale-to-width-down/100?cb=20250108174335",
["Wooden Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/2c/Wooden_Door.png/revision/latest?cb=20250111212634",
["Wooden Double Door"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/a/af/Wooden_Double_Door.png/revision/latest?cb=20250112101523",
["Wooden Helmet"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/2/20/Woodhelm.png/revision/latest/scale-to-width-down/100?cb=20250108174335",
["Wooden Leggings"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f8/Woodleg.png/revision/latest/scale-to-width-down/100?cb=20250108174456",
["Wooden Spear"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/17/Wooden_Spear.png/revision/latest?cb=20250407032830",
["Wool"] = "https://static.wikia.nocookie.net/play-rust/images/c/c9/Hemp_Clone_icon.png/revision/latest?cb=20170122060314",
["metal_node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["stone_node"] = "https://static.wikia.nocookie.net/play-rust/images/8/85/Stones_icon.png/revision/latest?cb=20150405123145",
["sulfur_node"] = "https://static.wikia.nocookie.net/play-rust/images/2/22/Sulfur_Ore_icon.png/revision/latest?cb=20151106061904",
["Wooden Crate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/00/Wooden_Crate.png/revision/latest/scale-to-width-down/180?cb=20250112010042",
["Locked Wooden Crate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/0/00/Wooden_Crate.png/revision/latest/scale-to-width-down/180?cb=20250112010042",
["Metal Crate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e7/Metal_Crate.png/revision/latest/scale-to-width-down/180?cb=20250112011044",
["Locked Metal Crate"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e7/Metal_Crate.png/revision/latest/scale-to-width-down/180?cb=20250112011044",
["Steel Crate"] = "https://static.wikia.nocookie.net/play-rust/images/9/90/Locked_Crate.jpg/revision/latest/scale-to-width-down/180?cb=20210105201339",
["Locked Steel Crate"] = "https://static.wikia.nocookie.net/play-rust/images/9/90/Locked_Crate.jpg/revision/latest/scale-to-width-down/180?cb=20210105201339",
["Food Crate"] = "https://static.wikia.nocookie.net/play-rust/images/d/d7/Basic_Crate.png/revision/latest/scale-to-width-down/177?cb=20250128033438",
["Timed Crate"] = "https://static.wikia.nocookie.net/play-rust/images/9/90/Locked_Crate.jpg/revision/latest/scale-to-width-down/180?cb=20210105201339",
["Care Package"] = "https://static.wikia.nocookie.net/play-rust/images/4/49/Airdrop_Supply_Crate.jpg/revision/latest/scale-to-width-down/300?cb=20140723124718",
["Trash Can"] = "https://static.wikia.nocookie.net/fallensurvival/images/6/6e/Trash.png/revision/latest/scale-to-width-down/320?cb=20240613051520",
["Oil Barrel"] = "https://static.wikia.nocookie.net/fallensurvival/images/0/06/Oil.png/revision/latest/scale-to-width-down/320?cb=20240613051409",
["Body Bag"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/6/6d/Body_Bag.png/revision/latest?format=original",
["Sleeper"] = "https://static.wikia.nocookie.net/play-rust/images/b/be/Sleeping_Bag_icon.png/revision/latest?cb=20160211200428",
["Wooden Boat"] = "https://static.wikia.nocookie.net/play-rust/images/c/c9/Screenshot_2-0.png/revision/latest/scale-to-width-down/283?cb=20200416084931",
["Military Boat"] = "https://static.wikia.nocookie.net/play-rust/images/c/c9/Screenshot_2-0.png/revision/latest/scale-to-width-down/283?cb=20200416084931",
["Salvaged Flycopter"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-transport-minicopter-300x300.png",
["Flycopter"] = "https://www.corrosionhour.com/wp-content/uploads/2021/06/rust-transport-minicopter-300x300.png",
}

FALLEN_WEAPON_DIRECT_ALIASES = {
["YellowKeycard"] = "Yellow Keycard",
["PurpleKeycard"] = "Purple Keycard",
["PinkKeycard"] = "Pink Keycard",
["RedKeycard"] = "Red Keycard",

["Blueberries"] = "Blueberry",
["Cactus Flesh"] = "Cactus flesh",
["Cactusflesh"] = "Cactus flesh",
["Circuit Board"] = "Circuit board",
["Circuit Boards"] = "Circuit board",
["Pink Keycard"] = "Pink Card",
["Power Cell"] = "Power cell",
["Purple Keycard"] = "Purple Card",
["Raspberries"] = "Raspberry",
["Red Keycard"] = "Red Card",
["SMG Receiver"] = "SMG receiver",
["Yellow Keycard"] = "Yellow Card",
["Ligther"] = "Lighter",
["lighter"] = "Lighter",
["Torch"] = "Lighter",
["Flashlight"] = "Lighter",
["AA12"] = "Military AA12",
["AK-47"] = "Salvaged AK47",
["AK4"] = "Salvaged AK4",
["AK47"] = "Salvaged AK47",
["AK74U"] = "Salvaged AK74u",
["AK74u"] = "Salvaged AK74u",
["Axe"] = "Steel Axe",
["Barret"] = "Military Barrett",
["Barrett"] = "Military Barrett",
["Bow"] = "Wooden Bow",
["Break Action"] = "Salvaged Break Action",
["C4"] = "Timed Charge",
["Charge"] = "Timed Charge",
["Crossbow"] = "Crossbow",
["Double Barrel"] = "Salvaged Double Barrel",
["Drill"] = "Mining Drill",
["Dynamite"] = "Dynamite Stick",
["Hatchet"] = "Stone Hatchet",
["M14"] = "Salvaged M14",
["M39"] = "Military M39",
["M4"] = "Military M4A1",
["M4A1"] = "Military M4A1",
["MP7"] = "Military MP7",
["Medkit"] = "Large Medkit",
["Military Barret"] = "Military Barrett",
["Nail Gun"] = "Nail Gun",
["Nailgun"] = "Nail Gun",
["P250"] = "Salvaged P250",
["PKM"] = "Military PKM",
["Pickaxe"] = "Stone Pickaxe",
["Pipe Rifle"] = "Salvaged Pipe Rifle",
["Pump Action"] = "Salvaged Pump Action",
["Python"] = "Salvaged Python",
["RPG"] = "Salvaged RPG",
["SMG"] = "Salvaged SMG",
["Shotgun"] = "Salvaged Shotgun",
["Skorpion"] = "Salvaged Skorpion",
["Sniper"] = "Salvaged Sniper",
["USP"] = "Military USP",
}

FALLEN_WEAPON_ICON_CACHE = FALLEN_WEAPON_ICON_CACHE or {}

-- Do not let stale keycard handles survive from older script versions.
FALLEN_WEAPON_ICON_CACHE["Yellow Keycard"] = nil
FALLEN_WEAPON_ICON_CACHE["Purple Keycard"] = nil
FALLEN_WEAPON_ICON_CACHE["Pink Keycard"] = nil
FALLEN_WEAPON_ICON_CACHE["Red Keycard"] = nil
FALLEN_WEAPON_ICON_CACHE["Yellow Card"] = nil
FALLEN_WEAPON_ICON_CACHE["Purple Card"] = nil
FALLEN_WEAPON_ICON_CACHE["Pink Card"] = nil
FALLEN_WEAPON_ICON_CACHE["Red Card"] = nil

FALLEN_ARMOR_ICON_CACHE = FALLEN_ARMOR_ICON_CACHE or {}
FALLEN_ARMOR_TARGET_CACHE = FALLEN_ARMOR_TARGET_CACHE or {}

function FALLEN_ARMOR_SAFE_NAME(inst)
    if not inst then return nil end
    local ok, name =
        pcall(function()
            if inst.get_name then
                return inst:get_name()
            end
            return inst.Name
        end)
    if ok then
        return name
    end
    return nil
end

function FALLEN_ARMOR_CHAR(p)
    if not p then return nil end

    if p.character_addr
        and p.character_addr ~= 0
        and rbx
        and type(rbx.instance) == "function"
    then
        local ok, char =
            pcall(
                rbx.instance,
                p.character_addr
            )
        if ok and char then
            return char
        end
    end

    if p.hrp_addr
        and p.hrp_addr ~= 0
        and rbx
        and type(rbx.instance) == "function"
    then
        local ok, hrp =
            pcall(
                rbx.instance,
                p.hrp_addr
            )

        if ok and hrp then
            local ok_parent, par =
                pcall(function()
                    return hrp:parent()
                end)

            if ok_parent and par then
                return par
            end
        end
    end

    if rbx
        and type(rbx.players_service) == "function"
        and p.name
    then
        local ok, ps =
            pcall(
                rbx.players_service
            )

        if ok and ps then
            local ok_plr, plr =
                pcall(function()
                    return ps:find_first_child(p.name)
                end)

            if ok_plr and plr then
                local ok_char, char =
                    pcall(function()
                        return plr:get_character()
                    end)

                if ok_char then
                    return char
                end
            end
        end
    end

    return nil
end

function FALLEN_ARMOR_NORMALIZE_ID(name)
    if not name then return nil end

    local id =
        string.match(
            tostring(name),
            "Armor[_%s]%d+"
        )

    if not id then
        return nil
    end

    id =
        string.gsub(
            id,
            " ",
            "_"
        )

    if id == "Armor_308"
        or id == "Armor_309"
    then
        return nil
    end

    return id
end

function FALLEN_ARMOR_SCAN(root, out_items, seen, depth, budget)
    if not root
        or depth > 2
    then
        return
    end

    budget = budget or { n = 0 }
    if budget.n >= 26 then
        return
    end

    local ok, children =
        pcall(function()
            return root:get_children()
        end)

    if not ok
        or type(children) ~= "table"
    then
        return
    end

    for _, child in ipairs(children) do
        budget.n = budget.n + 1
        if budget.n > 26 then
            return
        end

        local name =
            FALLEN_ARMOR_SAFE_NAME(child)

        local id =
            FALLEN_ARMOR_NORMALIZE_ID(name)

        local display =
            id
            and FALLEN_ARMOR_MAP[id]
            or nil

        if display
            and not seen[display]
        then
            seen[display] = true
            out_items[#out_items + 1] = display
        end

        if depth < 2
            and not (FAP_BODY_NAMES and name and FAP_BODY_NAMES[name])
            and name ~= "PlayerGui"
            and name ~= "PlayerScripts"
            and name ~= "StarterGear"
            and name ~= "Animate"
        then
            FALLEN_ARMOR_SCAN(
                child,
                out_items,
                seen,
                depth + 1,
                budget
            )
        end
    end
end

function FALLEN_ARMOR_PLAYER_KEY(p)
    if not p then return "nil" end
    return tostring(
        p.address
        or p.player_addr
        or p.character_addr
        or p.name
        or p.Name
        or p
    )
end

function FALLEN_ARMOR_CLEAN_TOOL_NAME(name)
    if not name
        or name == ""
    then
        return nil
    end

    name = tostring(name)
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")

    if name == "" then
        return nil
    end

    return name
end

function FALLEN_ARMOR_IS_ARMOR_OR_CLOTHING_NAME(name)
    if not name then
        return false
    end

    if FALLEN_ARMOR_MAP[name] then
        return true
    end

    for _, armor_name in pairs(FALLEN_ARMOR_MAP) do
        if name == armor_name then
            return true
        end
    end

    local lowered =
        string.lower(
            tostring(name)
        )

    local bad = {
        "pants",
        "shirt",
        "helmet",
        "chestplate",
        "leggings",
        "gloves",
        "boots",
        "hoodie",
        "hazmat",
        "balaclava",
        "cap",
        "wetsuit",
        "backpack",
        "armor",
        "footwraps",
        "handwraps",
        "head wrap",
        "jacket",
        "tank top",
        "shorts",
    }

    for _, key in ipairs(bad) do
        if string.find(
            lowered,
            key,
            1,
            true
        )
        then
            return true
        end
    end

    return false
end

function FALLEN_ARMOR_IS_WEAPON_NAME(name)
    if not name
        or name == ""
    then
        return false
    end

    if FALLEN_ARMOR_IS_ARMOR_OR_CLOTHING_NAME(name) then
        return false
    end

    if FALLEN_WEAPON_ITEMS[name] then
        return true
    end

    local lowered =
        string.lower(
            tostring(name)
        )

    local good = {
        "ak",
        "m4",
        "m39",
        "aa12",
        "mp7",
        "pkm",
        "usp",
        "barret",
        "barrett",
        "shotgun",
        "smg",
        "p250",
        "python",
        "rpg",
        "sniper",
        "bow",
        "spear",
        "nail",
        "grenade",
        "launcher",
        "axe",
        "pickaxe",
        "hatchet",
        "shovel",
        "drill",
        "chainsaw",
        "machete",
        "medkit",
        "bandage",
        "wire cutters",
        "dynamite",
        "charge",
        "hammer",
        "blueprint",
        "boulder",
        "lighter",
        "crossbow",
        "revolver",
        "rifle",
        "skorpion",
    }

    for _, key in ipairs(good) do
        if string.find(
            lowered,
            key,
            1,
            true
        )
        then
            return true
        end
    end

    return false
end

function FALLEN_ARMOR_FIND_TOOL_CLASS(char)
    return char:find_first_child_of_class("Tool")
end

function FALLEN_ARMOR_GET_TOOL_SAFE(char)
    if char.get_tool then
        return char:get_tool()
    end
    return nil
end

function FALLEN_ARMOR_GET_CHILDREN_SAFE(inst)
    return inst:get_children()
end

function FALLEN_ARMOR_GET_CLASS_SAFE(inst)
    return inst:get_class()
end

function FALLEN_ARMOR_WEAPON_NAME(target)
    if not target then
        return nil
    end

    for pass = 1, 7 do
        local value =
            pass == 1 and target.tool
            or (pass == 2 and target.weapon)
            or (pass == 3 and target.item)
            or (pass == 4 and target.equipped_tool)
            or (pass == 5 and target.held_item)
            or (pass == 6 and target.current_tool)
            or (pass == 7 and target.current_weapon)
            or nil
        if type(value) == "string" and value ~= "" then
            local name = FALLEN_ARMOR_CLEAN_TOOL_NAME(value)
            if FALLEN_ARMOR_IS_WEAPON_NAME(name) then
                return name
            end
        end
    end

    A.armor_weapon_cache = A.armor_weapon_cache or {}
    local pkey = FALLEN_ARMOR_PLAYER_KEY(target)
    local now = tick()
    local cached = A.armor_weapon_cache[pkey]
    if cached then
        local ttl = cached.w and 0.55 or 0.85
        if (now - (cached.t or 0)) < ttl then
            return cached.w
        end
    else
        cached = {}
        A.armor_weapon_cache[pkey] = cached
    end

    if rbx
        and type(rbx.instance) == "function"
    then
        local a1, a2, a3 = target.tool_addr, target.weapon_addr, target.item_addr
        for pass = 1, 3 do
            local addr = pass == 1 and a1 or (pass == 2 and a2 or a3)
            if addr and addr ~= 0 then
                local ok, inst = pcall(rbx.instance, addr)
                if ok and inst then
                    local name =
                        FALLEN_ARMOR_CLEAN_TOOL_NAME(
                            FALLEN_ARMOR_SAFE_NAME(inst)
                        )

                    if FALLEN_ARMOR_IS_WEAPON_NAME(name) then
                        cached.t = now
                        cached.w = name
                        return name
                    end
                end
            end
        end
    end

    -- Enforce 1 heavy character tool probe per frame across all players to prevent 20Hz UI stutter.
    if (tonumber(A.armor_weapon_scans_this_frame) or 0) >= 1 then
        return cached.w
    end
    A.armor_weapon_scans_this_frame = (tonumber(A.armor_weapon_scans_this_frame) or 0) + 1

    local char =
        FALLEN_ARMOR_CHAR(target)

    if char then
        local ok_tool, tool = pcall(FALLEN_ARMOR_FIND_TOOL_CLASS, char)
        if ok_tool and tool then
            local name =
                FALLEN_ARMOR_CLEAN_TOOL_NAME(
                    FALLEN_ARMOR_SAFE_NAME(tool)
                )

            if FALLEN_ARMOR_IS_WEAPON_NAME(name) then
                cached.t = now
                cached.w = name
                return name
            end
        end

        local ok_m, mtool = pcall(FALLEN_ARMOR_GET_TOOL_SAFE, char)
        if ok_m and mtool then
            local name = FALLEN_ARMOR_CLEAN_TOOL_NAME(FALLEN_ARMOR_SAFE_NAME(mtool))
            if FALLEN_ARMOR_IS_WEAPON_NAME(name) then
                cached.t = now
                cached.w = name
                return name
            end
        end

        local ok_children, children = pcall(FALLEN_ARMOR_GET_CHILDREN_SAFE, char)
        if ok_children and type(children) == "table" then
            for i = 1, #children do
                local child = children[i]
                local name = FALLEN_ARMOR_CLEAN_TOOL_NAME(FALLEN_ARMOR_SAFE_NAME(child))
                if name and not (FAP_BODY_NAMES and FAP_BODY_NAMES[name]) and FALLEN_ARMOR_IS_WEAPON_NAME(name) then
                    local ok_class, class = pcall(FALLEN_ARMOR_GET_CLASS_SAFE, child)
                    if (ok_class and (class == "Tool" or class == "Model")) or FALLEN_WEAPON_ITEMS[name] then
                        cached.t = now
                        cached.w = name
                        return name
                    end
                end
            end
        end
    end

    cached.t = now
    cached.w = nil
    return nil
end

function FALLEN_WEAPON_NORMALIZE(name)
    local s =
        tostring(name or "")

    s =
        string.lower(s)

    s =
        string.gsub(
            s,
            "[^%w]",
            ""
        )

    return s
end

function FALLEN_WEAPON_MAKE_FANDOM_FALLBACKS(url)
    local out = {}
    local seen = {}

    local function add(u)
        if u
            and u ~= ""
            and not seen[u]
        then
            out[#out + 1] = u
            seen[u] = true
        end
    end

    if not url then
        return out
    end

    local base =
        string.match(
            url,
            "^(.-)/revision/latest"
        )

    if base then
        add(
            base
            .. "/revision/latest?format=original"
        )

        add(
            base
            .. "/revision/latest/scale-to-width-down/180?format=original"
        )

        add(
            base
            .. "/revision/latest/scale-to-width-down/100?format=original"
        )
    end

    add(url)

    if string.find(
        url,
        "?",
        1,
        true
    )
    then
        add(
            url
            .. "&format=original"
        )
    else
        add(
            url
            .. "?format=original"
        )
    end

    return out
end

function FALLEN_WEAPON_DIRECT_URL(name)
    if not name then
        return nil
    end

    local raw =
        tostring(name)

    if FALLEN_WEAPON_DIRECT_ICON_URLS[raw] then
        return
            FALLEN_WEAPON_DIRECT_ICON_URLS[raw]
    end

    local alias =
        FALLEN_WEAPON_DIRECT_ALIASES[raw]

    if alias
        and FALLEN_WEAPON_DIRECT_ICON_URLS[alias]
    then
        return
            FALLEN_WEAPON_DIRECT_ICON_URLS[alias]
    end

    local normalized =
        FALLEN_WEAPON_NORMALIZE(raw)

    if alias then
        normalized =
            FALLEN_WEAPON_NORMALIZE(alias)
    end

    for key, url in pairs(
        FALLEN_WEAPON_DIRECT_ICON_URLS
    ) do
        local nk =
            FALLEN_WEAPON_NORMALIZE(key)

        if nk == normalized then
            return url
        end
    end

    for key, url in pairs(
        FALLEN_WEAPON_DIRECT_ICON_URLS
    ) do
        local nk =
            FALLEN_WEAPON_NORMALIZE(key)

        if normalized ~= ""
            and nk ~= ""
            and (
                string.find(
                    nk,
                    normalized,
                    1,
                    true
                )
                or string.find(
                    normalized,
                    nk,
                    1,
                    true
                )
            )
        then
            return url
        end
    end

    return nil
end

function FALLEN_WEAPON_ICON(name)
    if not name
        or type(LoadImage) ~= "function"
    then
        return nil
    end

    local key =
        tostring(name)

    local url =
        FALLEN_WEAPON_DIRECT_URL(key)

    if not url then
        return nil
    end

    local st =
        FALLEN_WEAPON_ICON_CACHE[key]

    if not st then
        local urls =
            FALLEN_WEAPON_MAKE_FANDOM_FALLBACKS(
                url
            )

        st = {
            urls = urls,
            index = 1,
            handle = nil,
            dead = false,
        }

        FALLEN_WEAPON_ICON_CACHE[key] = st

        if urls[1] then
            local ok, handle =
                pcall(
                    LoadImage,
                    urls[1]
                )

            if ok and handle then
                st.handle = handle
            end
        end
    end

    if st.dead then
        return nil
    end

    if st.ready and st.handle then
        return st.handle
    end

    if st.handle
        and type(IsImageReady) == "function"
    then
        local ok, ready =
            pcall(
                IsImageReady,
                st.handle
            )

        if ok
            and ready == true
        then
            st.ready = true
            return st.handle
        end
    end

    if st.handle
        and type(IsImageFailed) == "function"
    then
        local ok, failed =
            pcall(
                IsImageFailed,
                st.handle
            )

        if ok
            and failed == true
        then
            st.index =
                (st.index or 1)
                + 1

            st.handle = nil

            local next_url =
                st.urls
                and st.urls[st.index]

            if next_url then
                local load_ok, handle =
                    pcall(
                        LoadImage,
                        next_url
                    )

                if load_ok
                    and handle
                then
                    st.handle = handle
                end
            else
                st.dead = true
            end

            return nil
        end
    end

    -- Not ready yet: do not DrawImage until IsImageReady says true.
    return nil
end

function FALLEN_ARMOR_ITEMS(p)
    if not p then return {} end

    if type(A.armor_item_cache) ~= "table" then
        A.armor_item_cache = {}
    end

    local key = FALLEN_ARMOR_PLAYER_KEY(p)
    local now = tick()
    local cached = A.armor_item_cache[key]

    local armor_items = cached and cached.armor or nil
    local need_rescan = not cached or (now - (cached.t or 0)) >= 4.0

    if need_rescan and (tonumber(A.armor_scans_this_frame) or 0) < 1 then
        A.armor_scans_this_frame = (tonumber(A.armor_scans_this_frame) or 0) + 1
        armor_items = {}
        local seen = {}

        local char = FALLEN_ARMOR_CHAR(p)
        if char then
            FALLEN_ARMOR_SCAN(char, armor_items, seen, 0)
        end

        if #armor_items == 0 and rbx and type(rbx.players_service) == "function" and p.name then
            local ok, ps = pcall(rbx.players_service)
            if ok and ps then
                local ok_plr, plr = pcall(function()
                    return ps:find_first_child(p.name)
                end)
                if ok_plr and plr then
                    FALLEN_ARMOR_SCAN(plr, armor_items, seen, 0)
                end
            end
        end

        A.armor_item_cache[key] = {
            t = now,
            armor = armor_items,
        }
    end

    armor_items = armor_items or {}
    if S.armor_show_weapon ~= true then
        return armor_items
    end

    local weapon = FALLEN_ARMOR_WEAPON_NAME(p)
    if not weapon or weapon == "" then
        return armor_items
    end

    local combined = { "__weapon__" .. tostring(weapon) }
    for i = 1, #armor_items do
        combined[#combined + 1] = armor_items[i]
    end
    return combined
end

function FALLEN_ARMOR_REFRESH_SERVER_MEMBERS()
    local now = tick()

    if type(A.armor_server_members) == "table"
        and now - (tonumber(A.armor_server_members_t) or 0) < 2.0
    then
        return A.armor_server_members
    end

    local members = {}

    if rbx
        and type(rbx.players_service) == "function"
    then
        local ok_ps, ps =
            pcall(
                rbx.players_service
            )

        if ok_ps and ps then
            local ok_children, children =
                pcall(function()
                    return ps:get_children()
                end)

            if ok_children
                and type(children) == "table"
            then
                for _, plr in ipairs(children) do
                    local name =
                        FALLEN_ARMOR_SAFE_NAME(plr)

                    if name
                        and name ~= ""
                    then
                        local rec = {
                            player = plr,
                            character = nil,
                            alive = false,
                        }

                        local ok_char, char =
                            pcall(function()
                                return plr:get_character()
                            end)

                        if ok_char and char then
                            rec.character = char

                            local humanoid = nil

                            pcall(function()
                                humanoid =
                                    char:find_first_child_of_class(
                                        "Humanoid"
                                    )
                            end)

                            if humanoid then
                                local ok_hp, hp =
                                    pcall(function()
                                        return humanoid:health()
                                    end)

                                rec.alive =
                                    ok_hp
                                    and tonumber(hp) ~= nil
                                    and tonumber(hp) > 0
                            else
                                -- Some game character rigs may not expose a Humanoid
                                -- through the wrapper. Character existence still proves
                                -- that this Player is currently spawned on the server;
                                -- p.health below remains the secondary death check.
                                rec.alive = true
                            end
                        end

                        members[
                            string.lower(
                                tostring(name)
                            )
                        ] = rec
                    end
                end
            end
        end
    end

    A.armor_server_members = members
    A.armor_server_members_t = now

    return members
end

function FALLEN_ARMOR_ON_SERVER_AND_ALIVE(p)
    if not p then
        return false
    end

    if p.character_addr ~= nil then
        if p.character_addr == 0 then
            return false
        end
        if memory and type(memory.is_valid) == "function" and not memory.is_valid(p.character_addr) then
            return false
        end
        return true
    end

    local name =
        p.name
        or p.Name

    if not name
        or tostring(name) == ""
    then
        return false
    end

    local members =
        FALLEN_ARMOR_REFRESH_SERVER_MEMBERS()

    if type(members) ~= "table" then
        return false
    end

    local rec =
        members[
            string.lower(
                tostring(name)
            )
        ]

    if not rec
        or not rec.player
        or not rec.character
        or rec.alive ~= true
    then
        return false
    end

    return true
end

function FALLEN_ARMOR_VALID_PLAYER(p)
    if not p
        or p.is_self == true
        or p.is_knocked == true
        or p.is_dead == true
    then
        return false
    end

    -- Reject stale player-cache entries. players.get_all() can briefly retain
    -- old data after death/leave, so require the player to still exist in the
    -- live Players service and to have a living current Character.
    if FALLEN_ARMOR_ON_SERVER_AND_ALIVE(p) ~= true then
        return false
    end

    if p.health ~= nil
        and (tonumber(p.health) or 0) <= 1
    then
        return false
    end

    if p.address ~= nil
        and p.address == 0
    then
        return false
    end

    local pos =
        p.head_pos
        or p.position

    if not pos
        or pos.X == nil
        or pos.Y == nil
        or pos.Z == nil
    then
        return false
    end

    if pos.X == 0
        and pos.Y == 0
        and pos.Z == 0
    then
        return false
    end

    local max_dist =
        tonumber(S.armor_esp_range)
        or 1200

    if p.distance
        and tonumber(p.distance)
        and tonumber(p.distance) > max_dist
    then
        return false
    end

    return true
end

function FALLEN_ARMOR_HEAD_POS(p)
    if not p then return nil end

    if p.head_pos
        and p.head_pos.X
        and p.head_pos.Y
        and p.head_pos.Z
    then
        return p.head_pos
    end

    if p.position
        and p.position.X
        and p.position.Y
        and p.position.Z
    then
        return {
            X = p.position.X,
            Y = p.position.Y + 2.0,
            Z = p.position.Z,
        }
    end

    return nil
end

function FALLEN_ARMOR_ICON(name)
    if not name
        or type(LoadImage) ~= "function"
    then
        return nil
    end

    local urls =
        FALLEN_ARMOR_ICON_URLS[name]

    if type(urls) ~= "table"
        or #urls == 0
    then
        return nil
    end

    local st =
        FALLEN_ARMOR_ICON_CACHE[name]

    if not st then
        st = {
            index = 1,
            handle = nil,
            dead = false,
        }

        FALLEN_ARMOR_ICON_CACHE[name] = st
    end

    if st.dead then
        return nil
    end

    if not st.handle then
        local url =
            urls[st.index]

        if not url then
            st.dead = true
            return nil
        end

        local ok, handle =
            pcall(
                LoadImage,
                url
            )

        if ok and handle then
            st.handle = handle
        else
            st.index = st.index + 1
            return nil
        end
    end

    if st.ready and st.handle then
        return st.handle
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                st.handle
            )

        if ok and ready == true then
            st.ready = true
            return st.handle
        end
    end

    if type(IsImageFailed) == "function" then
        local ok, failed =
            pcall(
                IsImageFailed,
                st.handle
            )

        if ok and failed == true then
            st.index = st.index + 1
            st.handle = nil

            if not urls[st.index] then
                st.dead = true
            end
        end
    end

    return nil
end

function FALLEN_ARMOR_SHORT(name)
    local s =
        tostring(name or "?")

    local a, b =
        string.match(
            s,
            "^(%S+)%s+(%S+)"
        )

    if a and b then
        return
            string.sub(a, 1, 1)
            .. string.sub(b, 1, 1)
    end

    return string.sub(s, 1, 2)
end

function FALLEN_ARMOR_DRAW_ICON(name, x, y, size, alpha, boxed)
    alpha =
        clamp(
            tonumber(alpha) or 1,
            0,
            1
        )

    local is_weapon =
        type(name) == "string"
        and string.sub(name, 1, 10)
            == "__weapon__"

    local display_name =
        is_weapon
        and string.sub(name, 11)
        or name

    if boxed == true then
        if type(DrawBoxFilled) == "function" then
            DrawBoxFilled(
                x - 2,
                y - 2,
                x + size + 2,
                y + size + 2,
                0.025,
                0.026,
                0.032,
                0.80 * alpha
            )
        end

        if type(DrawBox) == "function" then
            DrawBox(
                x - 2,
                y - 2,
                x + size + 2,
                y + size + 2,
                is_weapon and 1.00 or 0.58,
                is_weapon and 0.82 or 0.68,
                is_weapon and 0.25 or 0.92,
                0.34 * alpha,
                1
            )
        end
    end

    local handle =
        is_weapon
        and FALLEN_WEAPON_ICON(display_name)
        or FALLEN_ARMOR_ICON(display_name)

    if handle
        and type(DrawImage) == "function"
    then
        DrawImage(
            handle,
            x,
            y,
            size,
            size,
            1,
            1,
            1,
            alpha,
            math.max(
                2,
                size * 0.12
            )
        )
    elseif type(DrawTextWithOutline) == "function" then
        DrawTextWithOutline(
            x + size * 0.5,
            y + size * 0.5 - 6,
            is_weapon
                and "W"
                or FALLEN_ARMOR_SHORT(display_name),
            is_weapon and 1.00 or 1,
            is_weapon and 0.82 or 1,
            is_weapon and 0.25 or 1,
            alpha,
            0,
            0,
            0,
            alpha
        )
    end
end

function FALLEN_ARMOR_SMOOTH_SCREEN(p, target_x, target_y)
    if type(A.armor_screen_smooth) ~= "table" then
        A.armor_screen_smooth = {}
    end

    local key =
        FALLEN_ARMOR_PLAYER_KEY(p)

    local now = tick()
    local rec =
        A.armor_screen_smooth[key]

    local smooth =
        clamp(
            tonumber(S.armor_esp_smooth) or 0,
            0,
            50
        )

    if smooth <= 0
        or not rec
    then
        A.armor_screen_smooth[key] = {
            x = target_x,
            y = target_y,
            t = now,
            seen = now,
        }

        return target_x, target_y
    end

    local dt =
        clamp(
            now - (rec.t or now),
            0,
            0.08
        )

    local a =
        1 / (1 + smooth * 0.16)

    a =
        clamp(
            a * math.max(1, dt * 60),
            0.035,
            1
        )

    rec.x =
        (rec.x or target_x)
        + (target_x - (rec.x or target_x)) * a

    rec.y =
        (rec.y or target_y)
        + (target_y - (rec.y or target_y)) * a

    rec.t = now
    rec.seen = now

    return rec.x, rec.y
end

function FALLEN_ARMOR_CLOSEST()
    if not players
        or type(players.get_all) ~= "function"
        or not aim
        or type(aim.world_to_screen) ~= "function"
    then
        return nil
    end

    local ok, list =
        pcall(
            players.get_all
        )

    if not ok
        or type(list) ~= "table"
    then
        return nil
    end

    local cross = type(crosshair_pos) == "function" and crosshair_pos() or nil
    if not cross or cross.X == nil or cross.Y == nil or (cross.X == 0 and cross.Y == 0) then
        local sw, sh = screen_size()
        cross = { X = sw * 0.5, Y = sh * 0.5 }
    end

    local best = nil
    local best_sd = 280

    for _, p in ipairs(list) do
        if FALLEN_ARMOR_VALID_PLAYER(p) then
            local pos =
                FALLEN_ARMOR_HEAD_POS(p)

            if pos then
                local scr = nil

                pcall(function()
                    scr =
                        aim.world_to_screen(pos)
                end)

                if scr
                    and scr.visible
                then
                    local dx =
                        (scr.X or 0)
                        - (cross.X or 0)

                    local dy =
                        (scr.Y or 0)
                        - (cross.Y or 0)

                    local sd =
                        math.sqrt(
                            dx * dx
                            + dy * dy
                        )

                    if sd < best_sd then
                        best_sd = sd
                        best = p
                    end
                end
            end
        end
    end

    return best
end

function FALLEN_ARMOR_DRAW_NORMAL()
    local target =
        FALLEN_ARMOR_CLOSEST()

    if not target then
        A.armor_target_alpha =
            lerp(
                A.armor_target_alpha or 0,
                0,
                0.18
            )
        return
    end

    local items =
        FALLEN_ARMOR_ITEMS(target)

    if type(items) ~= "table"
        or #items == 0
    then
        A.armor_target_alpha =
            lerp(
                A.armor_target_alpha or 0,
                0,
                0.12
            )
        return
    end

    A.armor_target_alpha =
        lerp(
            A.armor_target_alpha or 0,
            1,
            0.12
        )

    local alpha =
        A.armor_target_alpha

    local target_key =
        FALLEN_ARMOR_PLAYER_KEY(target)

    if target_key ~= A.armor_last_target_key then
        A.armor_last_target_key =
            target_key

        A.armor_panel_pulse_until =
            tick() + 0.45
    end

    local sw, sh =
        screen_size()

    -- Normal panel intentionally uses larger slots than On Player mode,
    -- matching the supplied target hotbar behavior.
    local size =
        clamp(
            (tonumber(S.armor_esp_size) or 18) * 2.25,
            24,
            72
        )

    local gap = 6
    local panel_pad = 10
    local name_h = 36

    local horiz_w =
        #items * size
        + math.max(0, #items - 1) * gap

    local horiz_h =
        size

    local vert_w =
        size

    local vert_h =
        #items * size
        + math.max(0, #items - 1) * gap

    local horiz_panel_w =
        horiz_w
        + panel_pad * 2

    local horiz_panel_h =
        horiz_h
        + name_h
        + 12

    local vert_panel_w =
        vert_w
        + panel_pad * 2

    local vert_panel_h =
        vert_h
        + name_h
        + 12

    -- Initial position only. After that, the user owns the position.
    if A.armor_hotbar_x == nil then
        A.armor_hotbar_x =
            sw * 0.5
    end

    if A.armor_hotbar_y == nil then
        A.armor_hotbar_y =
            sh * 0.72
    end

    if A.armor_draw_x == nil then
        A.armor_draw_x =
            A.armor_hotbar_x
    end

    if A.armor_draw_y == nil then
        A.armor_draw_y =
            A.armor_hotbar_y
    end

    local current_panel_w =
        A.armor_hotbar_vertical
        and vert_panel_w
        or horiz_panel_w

    local current_panel_h =
        A.armor_hotbar_vertical
        and vert_panel_h
        or horiz_panel_h

    local current_start_x =
        A.armor_hotbar_x
        - current_panel_w * 0.5

    local current_start_y =
        A.armor_hotbar_y
        - name_h

    local mx, my =
        mouse_pos()

    local lmb_down =
        key_down(0x01)

    local mouse_inside =
        mx >= current_start_x
        and my >= current_start_y
        and mx <= current_start_x + current_panel_w
        and my <= current_start_y + current_panel_h

    if lmb_down
        and not A.armor_dragging
        and mouse_inside
    then
        A.armor_dragging = true
        A.armor_drag_dx =
            mx - A.armor_hotbar_x
        A.armor_drag_dy =
            my - A.armor_hotbar_y

    elseif not lmb_down then
        A.armor_dragging = false
    end

    if A.armor_dragging then
        A.armor_hotbar_x =
            mx
            - (A.armor_drag_dx or 0)

        A.armor_hotbar_y =
            my
            - (A.armor_drag_dy or 0)
    end

    -- Same side behavior as the supplied working Armor ESP:
    -- horizontal in normal space, vertical when pushed to either edge.
    local horiz_left =
        A.armor_hotbar_x
        - horiz_panel_w * 0.5

    local horiz_right =
        A.armor_hotbar_x
        + horiz_panel_w * 0.5

    local edge_trigger = 12

    if not A.armor_hotbar_vertical then
        if horiz_panel_w > sw - 16
            or horiz_left < edge_trigger
            or horiz_right > sw - edge_trigger
        then
            A.armor_hotbar_vertical = true
        end
    else
        if horiz_panel_w <= sw - 16
            and A.armor_hotbar_x - horiz_panel_w * 0.5 > 80
            and A.armor_hotbar_x + horiz_panel_w * 0.5 < sw - 80
        then
            A.armor_hotbar_vertical = false
        end
    end

    local is_vertical =
        A.armor_hotbar_vertical == true

    local total_w =
        is_vertical
        and vert_w
        or horiz_w

    local total_h =
        is_vertical
        and vert_h
        or horiz_h

    local panel_w =
        is_vertical
        and vert_panel_w
        or horiz_panel_w

    local panel_h =
        is_vertical
        and vert_panel_h
        or horiz_panel_h

    -- Clamp the draggable panel so it cannot disappear off-screen.
    local min_x =
        8 + panel_w * 0.5

    local max_x =
        sw - 8 - panel_w * 0.5

    if min_x > max_x then
        min_x = sw * 0.5
        max_x = sw * 0.5
    end

    local center_y =
        A.armor_hotbar_y
        + (
            panel_h * 0.5
            - name_h
        )

    local min_center_y =
        8 + panel_h * 0.5

    local max_center_y =
        sh - 8 - panel_h * 0.5

    if min_center_y > max_center_y then
        min_center_y = sh * 0.5
        max_center_y = sh * 0.5
    end

    A.armor_hotbar_x =
        clamp(
            A.armor_hotbar_x,
            min_x,
            max_x
        )

    center_y =
        clamp(
            center_y,
            min_center_y,
            max_center_y
        )

    A.armor_hotbar_y =
        center_y
        - (
            panel_h * 0.5
            - name_h
        )

    -- Smooth movement, but faster while actively dragging.
    A.armor_draw_x =
        lerp(
            A.armor_draw_x,
            A.armor_hotbar_x,
            A.armor_dragging
                and 0.35
                or 0.16
        )

    A.armor_draw_y =
        lerp(
            A.armor_draw_y,
            A.armor_hotbar_y,
            A.armor_dragging
                and 0.35
                or 0.16
        )

    local start_x =
        A.armor_draw_x
        - total_w * 0.5

    local start_y =
        A.armor_draw_y

    if is_vertical then
        start_x =
            A.armor_draw_x
            - size * 0.5
    end

    local panel_x =
        A.armor_draw_x
        - panel_w * 0.5

    local panel_y =
        A.armor_draw_y
        - name_h

    local pulse = 0

    if tick() < (A.armor_panel_pulse_until or 0) then
        pulse =
            (
                A.armor_panel_pulse_until
                - tick()
            )
            / 0.45
    end

    if type(DrawBoxFilled) == "function" then
        DrawBoxFilled(
            panel_x,
            panel_y,
            panel_x + panel_w,
            panel_y + panel_h,
            0.010,
            0.010,
            0.014,
            0.58 * alpha
        )
    end

    if type(DrawBox) == "function" then
        DrawBox(
            panel_x,
            panel_y,
            panel_x + panel_w,
            panel_y + panel_h,
            0.58,
            0.68,
            0.96,
            0.12 * alpha,
            1
        )
    end

    FALLEN_ARMOR_DRAW_PANEL_GLOW(
        panel_x,
        panel_y,
        panel_w,
        panel_h,
        8,
        alpha
    )

    local display_name =
        tostring(
            target.name
            or target.display_name
            or "Player"
        )

    if type(DrawTextWithOutline) == "function" then
        DrawTextWithOutline(
            A.armor_draw_x,
            A.armor_draw_y - 31,
            display_name,
            1,
            1,
            1,
            alpha,
            0,
            0,
            0,
            alpha
        )
    end

    local hp =
        tonumber(target.health)
        or 0

    local max_hp =
        tonumber(target.max_health)
        or 100

    if max_hp <= 0 then
        max_hp = 100
    end

    local hp_frac =
        clamp(
            hp / max_hp,
            0,
            1
        )

    local hp_x =
        panel_x + panel_pad

    local hp_y =
        A.armor_draw_y - 13

    local hp_w =
        panel_w - panel_pad * 2

    if type(DrawBoxFilled) == "function" then
        DrawBoxFilled(
            hp_x,
            hp_y,
            hp_x + hp_w * hp_frac,
            hp_y + 5,
            1 - hp_frac,
            hp_frac,
            0.12,
            0.95 * alpha
        )
    end

    if type(DrawBox) == "function" then
        DrawBox(
            hp_x,
            hp_y,
            hp_x + hp_w,
            hp_y + 5,
            1,
            1,
            1,
            0.10 * alpha,
            1
        )
    end

    for i, item in ipairs(items) do
        local ix
        local iy

        if is_vertical then
            ix =
                A.armor_draw_x
                - size * 0.5

            iy =
                start_y
                + (i - 1) * (size + gap)
        else
            ix =
                start_x
                + (i - 1) * (size + gap)

            iy =
                start_y
        end

        FALLEN_ARMOR_DRAW_ICON(
            item,
            ix,
            iy,
            size,
            alpha,
            true
        )
    end
end

function FALLEN_ARMOR_DRAW_ONPLAYER_BACKPLATE(
    x,
    y,
    w,
    h,
    glass
)
    local old_alpha =
        MENU_RENDER_ALPHA

    local old_transform =
        MENU_UI_TRANSFORM_ACTIVE

    MENU_RENDER_ALPHA = 1
    MENU_UI_TRANSFORM_ACTIVE = false

    local radius =
        math.floor(
            clamp(
                math.min(w, h) * 0.20,
                4,
                8
            )
        )

    if glass == true then
        -- Glass = translucent black (fast small-radius fill).
        local gr = math.min(radius, 4)
        rounded_fill_alpha_safe(
            x,
            y,
            w,
            h,
            gr,
            {
                0.015,
                0.017,
                0.023,
                0.42
            }
        )

        -- Very subtle inner-looking highlight along the top.
        if type(DrawLine) == "function" then
            DrawLine(
                x + gr,
                y + 1,
                x + w - gr,
                y + 1,
                1,
                1,
                1,
                0.08,
                1
            )
        end
    else
        -- Background = fully opaque black using fast 6-primitive path.
        rounded_fill_opaque(
            x,
            y,
            w,
            h,
            radius,
            {
                0,
                0,
                0,
                1.00
            }
        )
    end

    MENU_RENDER_ALPHA =
        old_alpha

    MENU_UI_TRANSFORM_ACTIVE =
        old_transform
end

function FALLEN_ARMOR_DRAW_ON_PLAYERS()
    if not players
        or type(players.get_all) ~= "function"
        or not aim
        or type(aim.world_to_screen) ~= "function"
    then
        return
    end

    local ok, list =
        pcall(
            players.get_all
        )

    if not ok
        or type(list) ~= "table"
    then
        return
    end

    local icon =
        math.floor(
            clamp(
                tonumber(S.armor_esp_size) or 18,
                10,
                32
            )
        )

    local gap = 2
    local y_offset =
        icon + 10

    for idx = 1, #list do
        local p = list[idx]
        if FALLEN_ARMOR_VALID_PLAYER(p) then
            local pos =
                FALLEN_ARMOR_HEAD_POS(p)

            if pos then
                local ok_s, scr = pcall(aim.world_to_screen, pos)
                if ok_s
                    and scr
                    and scr.visible
                then
                    local sx, sy =
                        FALLEN_ARMOR_SMOOTH_SCREEN(
                            p,
                            scr.X,
                            scr.Y
                        )

                    local items =
                        FALLEN_ARMOR_ITEMS(p)

                    if type(items) == "table"
                        and #items > 0
                    then
                        local total_w =
                            #items * icon
                            + math.max(0, #items - 1) * gap

                        local start_x =
                            sx - total_w * 0.5

                        local y =
                            sy - y_offset

                        if S.armor_onplayer_background == true
                            or S.armor_onplayer_glass == true
                        then
                            local pad = 5

                            FALLEN_ARMOR_DRAW_ONPLAYER_BACKPLATE(
                                start_x - pad,
                                y - pad,
                                total_w + pad * 2,
                                icon + pad * 2,
                                S.armor_onplayer_glass == true
                            )
                        end

                        for i, item in ipairs(items) do
                            FALLEN_ARMOR_DRAW_ICON(
                                item,
                                start_x + (i - 1) * (icon + gap),
                                y,
                                icon,
                                1,
                                false
                            )
                        end
                    end
                end
            end
        end
    end
end

function FALLEN_ARMOR_ESP_TICK()
    if _G.FallenMenuReady ~= true
        or S.armor_esp_enabled ~= true
    then
        return
    end

    A.armor_scans_this_frame = 0
    A.armor_weapon_scans_this_frame = 0

    if tostring(S.armor_esp_mode) == "On Player" then
        FALLEN_ARMOR_DRAW_ON_PLAYERS()
    else
        FALLEN_ARMOR_DRAW_NORMAL()
    end
end

function FALLEN_ARMOR_MODE_DROPDOWN_STEP()
    local now = tick()

    if A.armor_mode_dropdown_last_t == nil then
        A.armor_mode_dropdown_last_t = now
    end

    local dt =
        clamp(
            now - A.armor_mode_dropdown_last_t,
            0,
            0.05
        )

    A.armor_mode_dropdown_last_t = now

    local target =
        A.armor_mode_dropdown_open
        and 1
        or 0

    local speed =
        target > (A.armor_mode_dropdown_anim or 0)
        and 16
        or 12

    A.armor_mode_dropdown_anim =
        exp_chase(
            A.armor_mode_dropdown_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.armor_mode_dropdown_anim or 0)
        - target
    ) < 0.0015
    then
        A.armor_mode_dropdown_anim = target
    end

    return
        clamp(
            A.armor_mode_dropdown_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_ARMOR_MODE_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        FALLEN_ARMOR_MODE_DROPDOWN_STEP()

    if anim <= 0.004
        and not A.armor_mode_dropdown_open
    then
        return false
    end

    local options = {
        "Normal",
        "On Player",
    }

    local item_h = 27
    local full_h =
        #options * item_h

    -- Same real downward unfolding as Aimbot -> Body Part.
    local eased =
        ease_out_cubic(anim)

    local visible_h =
        full_h * eased

    local panel_y = y
    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(
        x,
        panel_y,
        w,
        panel_h,
        7,
        0.9
    )

    rounded_fill(
        x,
        panel_y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            panel_y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy =
            panel_y
            + (i - 1) * item_h

        local item_reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if item_reveal > 0.12 then
            local item_hot =
                item_reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(S.armor_esp_mode or "Normal")
                == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "armor_mode_option:" .. tostring(option),
                    item_hot,
                    selected and C.text or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.armor_mode_dropdown_open
            then
                S.armor_esp_mode = option
                A.armor_mode_dropdown_open = false
                return true
            end
        end
    end

    return panel_hot
end

function FALLEN_ARMOR_SETTINGS_STEP()
    local now = tick()

    if A.armor_settings_last_t == nil then
        A.armor_settings_last_t = now
    end

    local dt =
        clamp(
            now - A.armor_settings_last_t,
            0,
            0.05
        )

    A.armor_settings_last_t = now

    local target =
        A.armor_settings_open
        and 1
        or 0

    local speed = 14

    A.armor_settings_anim =
        exp_chase(
            A.armor_settings_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.armor_settings_anim or 0) < 0.018
    then
        A.armor_settings_anim = 0
    elseif target == 1
        and (A.armor_settings_anim or 0) > 0.992
    then
        A.armor_settings_anim = 1
    end

    return
        clamp(
            A.armor_settings_anim or 0,
            0,
            1
        )
end

function FALLEN_ARMOR_GLOW_COLOR()
    return
        world_color_from_prefix(
            "armor_glow"
        )
end

function FALLEN_ARMOR_DRAW_PANEL_GLOW(
    x,
    y,
    w,
    h,
    radius,
    alpha_mul
)
    if S.armor_glow_enabled ~= true then
        return
    end

    local color =
        FALLEN_ARMOR_GLOW_COLOR()

    local strength =
        clamp(
            (tonumber(S.armor_glow_strength) or 100) / 100,
            0,
            2
        )

    local spread =
        clamp(
            tonumber(S.armor_glow_spread) or 14,
            2,
            35
        )

    if strength <= 0.001
        or (color[4] or 0) <= 0.001
    then
        return
    end

    -- Armor ESP is screen-space and must keep glowing when the menu is closed.
    -- UI helpers normally multiply by MENU_RENDER_ALPHA, which becomes 0.
    local old_menu_alpha =
        MENU_RENDER_ALPHA

    local old_transform =
        MENU_UI_TRANSFORM_ACTIVE

    MENU_RENDER_ALPHA = 1
    MENU_UI_TRANSFORM_ACTIVE = false

    for layer = 0, 7 do
        local t =
            layer / 7

        local falloff =
            1 - t

        local offset =
            t * spread

        local glow_alpha =
            0.42
            * strength
            * falloff
            * falloff
            * (color[4] or 1)
            * (alpha_mul or 1)

        FALLEN_DRAW_ROUNDED_GLOW_FRAME(
            x - offset,
            y - offset,
            w + offset * 2,
            h + offset * 2,
            radius + offset,
            {
                color[1],
                color[2],
                color[3],
                glow_alpha,
            },
            1
        )
    end

    MENU_RENDER_ALPHA = old_menu_alpha
    MENU_UI_TRANSFORM_ACTIVE = old_transform
end

function FALLEN_DRAW_ARMOR_SETTINGS_POPUP(
    mx,
    my,
    clicked,
    lmb,
    dots_x,
    dots_y
)
    local raw =
        FALLEN_ARMOR_SETTINGS_STEP()

    if raw <= 0.001
        and not A.armor_settings_open
    then
        return false
    end

    local parent_alpha =
        MENU_RENDER_ALPHA

    MENU_RENDER_ALPHA =
        parent_alpha
        * ease_out_cubic(raw)

    local anim =
        A.armor_settings_open
        and ease_out_cubic(raw)
        or ease_in_out_cubic(raw)

    local pw = 300
    local nested_glow = fallen_nested_amount(
        "armor:glow", S.armor_glow_enabled == true)
    local ph = 84 + 81 * nested_glow

    local base_px =
        dots_x - pw + 28

    local base_py =
        dots_y + 31

    -- Popup stays anchored and full-sized; only its alpha animates.
    local px = snap(base_px)
    local py = snap(base_py)
    local shell_h = ph

    local picker_active =
        A.world_color_picker_open
        and A.world_color_picker_key == "armor_glow"

    local interactive =
        raw > 0.96
        and A.armor_settings_open

    local ui_clicked =
        clicked
        and interactive
        and not picker_active

    FALLEN_POPUP_GLOW(
        px,
        py,
        pw,
        shell_h,
        11,
        1
    )

    rounded_fill(
        px,
        py,
        pw,
        shell_h,
        11,
        C.group_box_bg
    )

    text(
        px + 13,
        py + 12,
        "Armor ESP settings",
        C.text
    )

    if shell_h > 39 then
        line(
            px + 12,
            py + 34,
            px + pw - 12,
            py + 34,
            C.divider,
            1
        )
    end

    if raw > 0.001 then
        local row_x, row_w = px + 8, pw - 16
        local glow_y = py + 35
        local swatch_x = px + pw - 42
        local swatch_y = glow_y + 11
        local swatch_s = 18
        local swatch_hot = hover(mx, my,
            swatch_x, swatch_y, swatch_s, swatch_s)
        toggle_row(mx, my, ui_clicked and not swatch_hot,
            row_x, glow_y, row_w, "Glow", "armor_glow_enabled", false)
        color_preview(swatch_x, swatch_y, swatch_s,
            swatch_s, FALLEN_ARMOR_GLOW_COLOR())
        if ui_clicked and swatch_hot then
            fallen_open_color_at("armor_glow", swatch_x, swatch_y, swatch_s)
        end
        line(px + 12, glow_y + 40, px + pw - 12,
            glow_y + 40, C.divider, 1)

        local nested_row = 41 * nested_glow
        local old_alpha = MENU_RENDER_ALPHA
        if nested_glow > 0.015 then
            MENU_RENDER_ALPHA = old_alpha * fallen_nested_alpha(nested_glow)
            local can_edit = ui_clicked and nested_glow > 0.96
            slider_row(mx, my, can_edit, lmb and nested_glow > 0.96,
                row_x + 13, py + 76, row_w - 13,
                "Strength", "armor_glow_strength", 0, 200, "int")
            line(px + 12, py + 75 + nested_row,
                px + pw - 12, py + 75 + nested_row, C.divider, 1)
            slider_row(mx, my, can_edit, lmb and nested_glow > 0.96,
                row_x + 13, py + 76 + nested_row, row_w - 13,
                "Spread", "armor_glow_spread", 2, 35, "int")
            MENU_RENDER_ALPHA = old_alpha
        end
        if not S.armor_glow_enabled
            and (A.active_slider == "armor_glow_strength"
                or A.active_slider == "armor_glow_spread") then
            A.active_slider = nil
        end
    end

    local popup_hot =
        hover(
            mx,
            my,
            px,
            py,
            pw,
            shell_h
        )

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    -- Remains open until LMB on the same three-dots control.

    MENU_RENDER_ALPHA =
        parent_alpha

    return popup_hot
end

function FALLEN_ARMOR_ONPLAYER_OPTIONS_STEP()
    local now = tick()

    if A.armor_onplayer_options_last_t == nil then
        A.armor_onplayer_options_last_t = now
    end

    local dt =
        clamp(
            now - A.armor_onplayer_options_last_t,
            0,
            0.05
        )

    A.armor_onplayer_options_last_t = now

    local target =
        tostring(S.armor_esp_mode or "Normal")
            == "On Player"
        and 1
        or 0

    local speed =
        target > (A.armor_onplayer_options_anim or 0)
        and 12
        or 10

    A.armor_onplayer_options_anim =
        exp_chase(
            A.armor_onplayer_options_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.armor_onplayer_options_anim or 0)
        - target
    ) < 0.002
    then
        A.armor_onplayer_options_anim = target
    end

    return
        clamp(
            A.armor_onplayer_options_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_ARMOR_PAGE(
    mx,
    my,
    clicked,
    lmb,
    rmb_clicked,
    x,
    y,
    w
)
    local settings_w =
        math.floor(
            w * 0.48
        )

    local popup_open =
        A.armor_settings_open
        or (A.armor_settings_anim or 0) > 0.02

    local base_clicked =
        clicked
        and not popup_open

    local onplayer_anim =
        FALLEN_ARMOR_ONPLAYER_OPTIONS_STEP()

    local onplayer_eased =
        smooth01(
            onplayer_anim
        )

    local extra_h =
        82 * onplayer_eased

    section_title(
        x,
        y,
        "Armor ESP"
    )

    card(
        x,
        y + 25,
        settings_w,
        255 + extra_h,
        11
    )

    local dots_x =
        x + settings_w - 79

    local dots_y =
        y + 40

    local dots_hot =
        hover(
            mx,
            my,
            dots_x,
            dots_y,
            27,
            25
        )

    toggle_row(
        mx,
        my,
        base_clicked and not dots_hot,
        x,
        y + 32,
        settings_w,
        "Armor ESP",
        "armor_esp_enabled",
        true
    )

    local armor_row_hot =
        hover(
            mx,
            my,
            x,
            y + 32,
            settings_w,
            41
        )

    if clicked and dots_hot then
        A.armor_settings_open =
            not A.armor_settings_open

        A.armor_mode_dropdown_open = false
        numeric_stop(true)
    end

    line(
        x + 12,
        y + 72,
        x + settings_w - 12,
        y + 72,
        C.divider,
        1
    )

    local mode_row_y =
        y + 73

    local mode_box_w =
        math.min(
            130,
            settings_w * 0.44
        )

    local mode_box_x =
        x
        + settings_w
        - mode_box_w
        - 12

    local mode_box_y =
        mode_row_y + 8

    local mode_box_hot =
        hover(
            mx,
            my,
            mode_box_x,
            mode_box_y,
            mode_box_w,
            25
        )

    text(
        x + 13,
        mode_row_y + 14,
        "Mode",
        FALLEN_HOVER_TEXT(
            "armor_mode_label",
            row_hover(
                mx,
                my,
                x,
                mode_row_y,
                settings_w,
                41
            ),
            C.text
        )
    )

    rounded_fill(
        mode_box_x,
        mode_box_y,
        mode_box_w,
        25,
        6,
        mode_box_hot
            and { 0.110, 0.115, 0.135, 1 }
            or C.toggle_off
    )

    text(
        mode_box_x + 10,
        mode_box_y + 7,
        tostring(S.armor_esp_mode or "Normal"),
        FALLEN_HOVER_TEXT(
            "armor_mode_value",
            mode_box_hot,
            C.text
        )
    )

    text(
        mode_box_x + mode_box_w - 18,
        mode_box_y + 7,
        A.armor_mode_dropdown_open and "^" or "v",
        C.text_dim
    )

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "armor_mode_dropdown_open"
        )
        and not popup_open
        and mode_box_hot
    then
        A.armor_mode_dropdown_open =
            not A.armor_mode_dropdown_open

        if A.armor_mode_dropdown_open then
            numeric_stop(true)
        end
    end

    local controls_clicked =
        clicked
        and not popup_open
        and not A.armor_mode_dropdown_open

    line(
        x + 12,
        y + 113,
        x + settings_w - 12,
        y + 113,
        C.divider,
        1
    )

    local old_show_weapon =
        S.armor_show_weapon == true

    toggle_row(
        mx,
        my,
        controls_clicked,
        x,
        y + 114,
        settings_w,
        "Show Weapon",
        "armor_show_weapon",
        false
    )

    if old_show_weapon
        ~= (S.armor_show_weapon == true)
    then
        FALLEN_WEAPON_ICON_CACHE = {}
        A.armor_item_cache = {}
    end

    -- Conditional On Player rows. Both fade/reveal while the lower
    -- sliders are smoothly pushed down.
    line(
        x + 12,
        y + 154,
        x + settings_w - 12,
        y + 154,
        C.divider,
        1
    )

    if onplayer_anim > 0.01 then
        local old_alpha =
            MENU_RENDER_ALPHA

        MENU_RENDER_ALPHA =
            old_alpha
            * onplayer_eased

        local can_click_extra =
            controls_clicked
            and onplayer_anim > 0.92

        local old_background =
            S.armor_onplayer_background == true

        toggle_row(
            mx,
            my,
            can_click_extra,
            x,
            y + 155,
            settings_w,
            "Background",
            "armor_onplayer_background",
            false
        )

        -- Background and Glass are alternative styles.
        if old_background
            ~= (S.armor_onplayer_background == true)
            and S.armor_onplayer_background == true
        then
            S.armor_onplayer_glass = false
        end

        line(
            x + 12,
            y + 195,
            x + settings_w - 12,
            y + 195,
            C.divider,
            1
        )

        local old_glass =
            S.armor_onplayer_glass == true

        toggle_row(
            mx,
            my,
            can_click_extra,
            x,
            y + 196,
            settings_w,
            "Glass",
            "armor_onplayer_glass",
            false
        )

        if old_glass
            ~= (S.armor_onplayer_glass == true)
            and S.armor_onplayer_glass == true
        then
            S.armor_onplayer_background = false
        end

        MENU_RENDER_ALPHA =
            old_alpha
    end

    local size_y =
        y + 155 + extra_h

    local distance_y =
        y + 196 + extra_h

    local smooth_y =
        y + 237 + extra_h

    line(
        x + 12,
        size_y - 1,
        x + settings_w - 12,
        size_y - 1,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        size_y,
        settings_w,
        "Size",
        "armor_esp_size",
        10,
        32,
        "int"
    )

    line(
        x + 12,
        distance_y - 1,
        x + settings_w - 12,
        distance_y - 1,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        distance_y,
        settings_w,
        "Max Distance",
        "armor_esp_range",
        100,
        3000,
        "int"
    )

    line(
        x + 12,
        smooth_y - 1,
        x + settings_w - 12,
        smooth_y - 1,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        smooth_y,
        settings_w,
        "Smooth",
        "armor_esp_smooth",
        0,
        50,
        "int"
    )

    local mode_dropdown_hot =
        FALLEN_DRAW_ARMOR_MODE_DROPDOWN(
            mx,
            my,
            clicked and not popup_open,
            mode_box_x,
            mode_box_y + 30,
            mode_box_w
        )

    if clicked
        and A.armor_mode_dropdown_open
        and not mode_box_hot
        and not mode_dropdown_hot
        and not popup_open
    then
        A.armor_mode_dropdown_open = false
    end

    FALLEN_DRAW_ARMOR_SETTINGS_POPUP(
        mx,
        my,
        clicked,
        lmb,
        dots_x,
        dots_y
    )

end

hooks.on_render(function()
    local ok, err =
        pcall(
            FALLEN_ARMOR_ESP_TICK
        )

    if not ok then
        FALLEN_ARMOR_LAST_ERROR =
            FALLEN_ARMOR_LAST_ERROR
            or 0

        if tick() - FALLEN_ARMOR_LAST_ERROR > 2 then
            FALLEN_ARMOR_LAST_ERROR = tick()

            if type(warn) == "function" then
                warn(
                    SYS
                    .. "Armor ESP: "
                    .. tostring(err)
                )
            elseif type(print) == "function" then
                print(
                    SYS
                    .. "Armor ESP: "
                    .. tostring(err)
                )
            end
        end
    end
end)

if hooks
    and type(hooks.on_player_leave) == "function"
then
    hooks.on_player_leave(function(addr)
        if FAP.locked_target_addr == addr then
            FAP.locked_target_addr = nil
        end
    end)
end

-- =========================================================
-- Resource ESP runtime
-- Functional port of the user's supplied World ESP.
-- No aura, no chams, no animals: only ores / plants / berries / wool.
-- =========================================================

local WORLD_RESOURCES = {
    {
        id = "stone_node",
        state = "world_stone_node",
        folder = "Nodes",
        names = { ["Stone_Node"] = true },
        label = "Stone",
        color = { 0.55, 0.55, 0.55, 1 },
        icon_names = {
            "Stone",
            "Stones",
            "Stone Ore",
            "Stone Node",
        },
        short = "ST",
    },
    {
        id = "metal_node",
        state = "world_metal_node",
        folder = "Nodes",
        names = { ["Metal_Node"] = true },
        label = "Metal",
        color = { 0.70, 0.55, 0.35, 1 },
        icon_names = {
            "Metal Ore",
            "Metal",
            "Metal Node",
        },
        short = "ME",
    },
    {
        id = "phosphate_node",
        state = "world_phosphate_node",
        folder = "Nodes",
        names = { ["Phosphate_Node"] = true },
        label = "Phosphate",
        color = { 0.25, 0.85, 0.25, 1 },
        icon_names = {
            "Phosphate",
            "Phosphate Node",
            "Sulfur Ore",
            "Sulfur",
        },
        short = "PH",
    },

    {
        id = "corn_plant",
        state = "world_corn_plant",
        folder = "Plants",
        names = { ["Corn Plant"] = true },
        label = "Corn",
        color = { 1.00, 0.90, 0.25, 1 },
        icon_names = { "Corn", "Corn Plant" },
        short = "CO",
    },
    {
        id = "tomato_plant",
        state = "world_tomato_plant",
        folder = "Plants",
        names = { ["Tomato Plant"] = true },
        label = "Tomato",
        color = { 1.00, 0.30, 0.30, 1 },
        icon_names = { "Tomato", "Tomato Plant" },
        short = "TO",
    },
    {
        id = "pumpkin_plant",
        state = "world_pumpkin_plant",
        folder = "Plants",
        names = { ["Pumpkin Plant"] = true },
        label = "Pumpkin",
        color = { 1.00, 0.50, 0.10, 1 },
        icon_names = { "Pumpkin", "Pumpkin Plant" },
        short = "PU",
    },
    {
        id = "lemon_plant",
        state = "world_lemon_plant",
        folder = "Plants",
        names = { ["Lemon Plant"] = true },
        label = "Lemon",
        color = { 1.00, 1.00, 0.30, 1 },
        icon_names = { "Lemon", "Lemon Plant" },
        short = "LE",
    },
    {
        id = "raspberry_plant",
        state = "world_raspberry_plant",
        folder = "Plants",
        names = { ["Raspberry Plant"] = true },
        label = "Raspberry",
        color = { 0.90, 0.20, 0.50, 1 },
        icon_names = {
            "Raspberry",
            "Raspberries",
            "Raspberry Plant",
        },
        short = "RA",
    },
    {
        id = "blueberry_plant",
        state = "world_blueberry_plant",
        folder = "Plants",
        names = { ["Blueberry Plant"] = true },
        label = "Blueberry",
        color = { 0.30, 0.35, 1.00, 1 },
        icon_names = {
            "Blueberry",
            "Blueberries",
            "Blueberry Plant",
        },
        short = "BL",
    },
    {
        id = "wool_plant",
        state = "world_wool_plant",
        folder = "Plants",
        names = {
            ["Wool Plant"] = true,
            ["Wool"] = true,
        },
        label = "Wool",
        color = { 0.90, 0.90, 0.90, 1 },
        icon_names = {
            "Wool",
            "Wool Plant",
            "Cloth",
        },
        short = "WO",
    },
}

for _, cfg in ipairs(WORLD_RESOURCES) do
    local ui =
        WORLD_UI_BY_ID[
            cfg.id
        ]

    if ui then
        cfg.direct_urls =
            ui.direct_urls

        cfg.local_icon_path =
            ui.local_icon_path
    end
end


-- House/Base objects from the user's known-working K1_BASE_ITEMS list.
-- These are intentionally text-only for now.
WORLD_BASE_ITEMS = {
    { id = "base_cabinet", label = "Base Cabinet", names = { ["Base Cabinet"] = true, ["Cabinet"] = true }, color = { 1.00, 0.80, 0.05, 1 }, sx = 4, sy = 4, sz = 4 },
    { id = "storage_cabinet", label = "Storage Cabinet", names = { ["Storage Cabinet"] = true, ["Large Cabinet"] = true }, color = { 0.60, 0.40, 0.20, 1 }, sx = 4, sy = 4, sz = 4 },
    { id = "small_box", label = "Small Box", names = { ["Small Storage Box"] = true, ["Small Box"] = true }, color = { 0.50, 0.30, 0.10, 1 }, sx = 3, sy = 3, sz = 3 },
    { id = "large_box", label = "Large Box", names = { ["Large Storage Box"] = true, ["Large Box"] = true }, color = { 0.65, 0.42, 0.20, 1 }, sx = 4, sy = 4, sz = 4 },

    { id = "wooden_door", label = "Wooden Door", names = { ["Wooden Door"] = true }, color = { 0.50, 0.30, 0.10, 1 }, sx = 4, sy = 6, sz = 1 },
    { id = "wooden_double_door", label = "Wooden Double Door", names = { ["Wooden Double Door"] = true }, color = { 0.50, 0.30, 0.10, 1 }, sx = 6, sy = 6, sz = 1 },
    { id = "salvaged_door", label = "Salvaged Door", names = { ["Salvaged Metal Door"] = true }, color = { 0.45, 0.45, 0.55, 1 }, sx = 4, sy = 6, sz = 1 },
    { id = "metal_door", label = "Metal Door", names = { ["Metal Door"] = true }, color = { 0.55, 0.55, 0.65, 1 }, sx = 4, sy = 6, sz = 1 },
    { id = "metal_double_door", label = "Metal Double Door", names = { ["Metal Double Door"] = true }, color = { 0.55, 0.55, 0.65, 1 }, sx = 6, sy = 6, sz = 1 },
    { id = "steel_door", label = "Steel Door", names = { ["Steel Door"] = true }, color = { 0.75, 0.75, 0.85, 1 }, sx = 4, sy = 6, sz = 1 },
    { id = "steel_double_door", label = "Steel Double Door", names = { ["Steel Double Door"] = true }, color = { 0.75, 0.75, 0.85, 1 }, sx = 6, sy = 6, sz = 1 },
    { id = "trap_door", label = "Trap Door", names = { ["Trap Door"] = true }, color = { 0.45, 0.38, 0.30, 1 }, sx = 4, sy = 1, sz = 4 },
    { id = "triangle_trap_door", label = "Triangle Trap Door", names = { ["Triangle Trap Door"] = true }, color = { 0.45, 0.38, 0.30, 1 }, sx = 4, sy = 1, sz = 4 },
    { id = "garage_door", label = "Garage Door", names = { ["Garage Door"] = true }, color = { 0.50, 0.50, 0.58, 1 }, sx = 7, sy = 7, sz = 1 },

    { id = "sleeping_bag", label = "Sleeping Bag", names = { ["Sleeping Bag"] = true }, color = { 0.80, 0.20, 0.20, 1 }, sx = 4, sy = 1, sz = 5 },
    { id = "shotgun_turret", label = "Shotgun Turret", names = { ["Shotgun Turret"] = true }, color = { 1.00, 0.30, 0.30, 1 }, sx = 4, sy = 4, sz = 4 },
    { id = "auto_turret", label = "Auto Turret", names = { ["Auto Turret"] = true }, color = { 1.00, 0.20, 0.20, 1 }, sx = 4, sy = 4, sz = 4 },

    { id = "small_battery", label = "Small Battery", names = { ["Small Battery"] = true }, color = { 0.20, 0.60, 0.20, 1 }, sx = 3, sy = 3, sz = 3 },
    { id = "medium_battery", label = "Medium Battery", names = { ["Medium Battery"] = true }, color = { 0.30, 0.70, 0.30, 1 }, sx = 4, sy = 4, sz = 4 },
    { id = "large_battery", label = "Large Battery", names = { ["Large Battery"] = true }, color = { 0.40, 0.80, 0.40, 1 }, sx = 4, sy = 4, sz = 4 },
    { id = "solar_panel", label = "Solar Panel", names = { ["Solar Panel"] = true }, color = { 0.20, 0.40, 0.85, 1 }, sx = 5, sy = 2, sz = 1 },
    { id = "windmill", label = "Windmill", names = { ["Windmill"] = true }, color = { 0.65, 0.65, 0.65, 1 }, sx = 7, sy = 10, sz = 7 },
}

-- =========================================================
-- Base / House 3D tuning helpers
-- Deliberately global: the host Lua has a 200-local main-chunk limit.
-- =========================================================

function world_base_color_prefix(id)
    return "world_base_color_" .. tostring(id)
end

function world_base_rgb_to_hsv(r, g, b)
    r = clamp(tonumber(r) or 1, 0, 1)
    g = clamp(tonumber(g) or 1, 0, 1)
    b = clamp(tonumber(b) or 1, 0, 1)

    local mx = math.max(r, g, b)
    local mn = math.min(r, g, b)
    local d = mx - mn

    local h = 0
    if d > 0.000001 then
        if mx == r then
            h = ((g - b) / d) % 6
        elseif mx == g then
            h = ((b - r) / d) + 2
        else
            h = ((r - g) / d) + 4
        end
        h = h / 6
    end

    local s = mx <= 0 and 0 or (d / mx)
    return h, s, mx
end

function world_base_ensure_state(cfg)
    if not cfg or not cfg.id then
        return
    end

    local p = "world_base_" .. tostring(cfg.id)

    if S[p] == nil then S[p] = false end
    if S[p .. "_sx"] == nil then S[p .. "_sx"] = cfg.sx or 4 end
    if S[p .. "_sy"] == nil then S[p .. "_sy"] = cfg.sy or 4 end
    if S[p .. "_sz"] == nil then S[p .. "_sz"] = cfg.sz or 4 end

    if S[p .. "_ox"] == nil then S[p .. "_ox"] = 0 end
    if S[p .. "_oy"] == nil then S[p .. "_oy"] = 0 end
    if S[p .. "_oz"] == nil then S[p .. "_oz"] = 0 end

    if S[p .. "_thick"] == nil then S[p .. "_thick"] = 1.4 end

    local cp = world_base_color_prefix(cfg.id)

    if S[cp .. "_h"] == nil
        or S[cp .. "_s"] == nil
        or S[cp .. "_v"] == nil
        or S[cp .. "_alpha"] == nil
    then
        local c = cfg.color or {1, 1, 1, 1}
        local h, s, v =
            world_base_rgb_to_hsv(
                c[1] or 1,
                c[2] or 1,
                c[3] or 1
            )

        if S[cp .. "_h"] == nil then S[cp .. "_h"] = h end
        if S[cp .. "_s"] == nil then S[cp .. "_s"] = s end
        if S[cp .. "_v"] == nil then S[cp .. "_v"] = v end
        if S[cp .. "_alpha"] == nil then
            S[cp .. "_alpha"] =
                math.floor(
                    clamp(c[4] or 1, 0, 1) * 100 + 0.5
                )
        end
    end
end

function world_base_enabled(cfg)
    if not cfg then
        return false
    end
    world_base_ensure_state(cfg)
    return S["world_base_" .. tostring(cfg.id)] == true
end

function world_any_base_enabled()
    for i = 1, #WORLD_BASE_ITEMS do
        if world_base_enabled(WORLD_BASE_ITEMS[i]) then
            return true
        end
    end
    return false
end

-- Fallback edge list: a cuboid has exactly 12 edges.
WORLD_BASE_BOX_EDGES = {
    {1,2}, {2,3}, {3,4}, {4,1},
    {5,6}, {6,7}, {7,8}, {8,5},
    {1,5}, {2,6}, {3,7}, {4,8},
}

function world_base_compact_row(mx, my, clicked, x, y, w, cfg)
    if not cfg then return end
    world_base_ensure_state(cfg)

    local h = 41
    local hot = row_hover(mx, my, x, y, w, h)
    if hot then
        rounded_fill(x + 5, y + 4, w - 10, h - 8, 5, C.button_hovered)
    end
    local key = "world_base_" .. tostring(cfg.id)
    local enabled = S[key] == true
    local prefix = world_base_color_prefix(cfg.id)
    local col = world_color_from_prefix(prefix)

    -- Same smooth tick and text motion as Menu settings / FOV / Resources.
    fallen_draw_settings_check(x, y, cfg.label, key, hot)

    -- Compact Neverlose-like checklist: check at left, color at far right.
    local swatch_s = 18
    local swatch_x = x + w - swatch_s - 12
    local swatch_y = y + 11
    local swatch_hot = hover(mx, my,
        swatch_x, swatch_y, swatch_s, swatch_s)
    world_square_swatch(swatch_x, swatch_y, swatch_s, col)

    if clicked and swatch_hot then
        FALLEN_COLOR_INPUT_STOP(true)

        if A.world_color_picker_open
            and A.world_color_picker_key == prefix
        then
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
        else
            A.world_color_picker_key = prefix
            A.world_color_picker_open = true
            A.world_color_picker_drag = nil
            A.fov_picker_open = false
            A.fov_picker_drag = nil
        end

        A.world_color_picker_anchor_x = FALLEN_UI_X(swatch_x)
        A.world_color_picker_anchor_y = FALLEN_UI_Y(swatch_y)
        A.world_color_picker_anchor_w = FALLEN_UI_LEN(swatch_s)
        A.world_color_picker_anchor_h = FALLEN_UI_LEN(swatch_s)

        if numeric_stop then
            numeric_stop(true)
        end

        return
    end

    if clicked and hot and not swatch_hot then
        S[key] = not enabled
        WORLD_ESP.last_scan = -100
    end

end

local WORLD_ESP = {
    folders = {
        Nodes = nil,
        Plants = nil,
        Bases = nil,
        Drops = nil,
        VFX = nil,
    },

    entries = {},
    base_entries = {},
    drop_entries = {},
    body_bag_entries = {},

    -- Visual Grenade runtime is independent from the World ESP master.
    grenade_entries = {},
    grenade_tracks = {},
    grenade_last_scan = -100,
    grenade_icon = nil,

    last_scan = -100,

    icons = {},
    icon_queue = {},
    icon_pending = {},
    icon_thread = nil,
    icon_busy = false,
}

local function world_inst_valid(inst)
    if not inst then
        return false
    end

    local valid = true

    pcall(function()
        if inst.is_valid then
            valid = inst:is_valid() == true
        end
    end)

    return valid
end

local function world_inst_name(inst)
    if not inst then
        return nil
    end

    local name = nil

    pcall(function()
        name = inst:get_name()
    end)

    if name == nil then
        pcall(function()
            name = inst.Name
        end)
    end

    return name
        and tostring(name)
        or nil
end

local function world_inst_class(inst)
    if not inst then
        return nil
    end

    local class = nil

    pcall(function()
        class = inst:get_class()
    end)

    if class == nil then
        pcall(function()
            class = inst.ClassName
        end)
    end

    return class
        and tostring(class)
        or nil
end

local function world_children(inst)
    if not inst then
        return {}
    end

    local children = nil

    pcall(function()
        children = inst:get_children()
    end)

    if type(children) == "table" then
        return children
    end

    return {}
end

local function world_find_child(inst, name)
    if not inst then
        return nil
    end

    local child = nil

    pcall(function()
        child =
            inst:find_first_child(
                name
            )
    end)

    return child
end

local function world_part_pos(inst, depth)
    if not inst then
        return nil
    end

    depth =
        tonumber(depth)
        or 0

    local pos = nil

    pcall(function()
        local class =
            world_inst_class(inst)

        if class == "Part"
            or class == "MeshPart"
            or class == "UnionOperation"
            or class == "BasePart"
        then
            pos = inst:get_position()
        end
    end)

    if pos
        and pos.X ~= nil
        and pos.Y ~= nil
        and pos.Z ~= nil
    then
        return pos
    end

    local main =
        world_find_child(
            inst,
            "Main"
        )

    if main
        and main ~= inst
    then
        pcall(function()
            pos = main:get_position()
        end)

        if pos
            and pos.X ~= nil
            and pos.Y ~= nil
            and pos.Z ~= nil
        then
            return pos
        end
    end

    if depth >= 2 then
        return nil
    end

    local children =
        world_children(inst)

    -- Prefer BaseParts on this level.
    for _, child in ipairs(children) do
        local class =
            world_inst_class(child)

        if class == "Part"
            or class == "MeshPart"
            or class == "UnionOperation"
            or class == "BasePart"
        then
            pcall(function()
                pos =
                    child:get_position()
            end)

            if pos
                and pos.X ~= nil
                and pos.Y ~= nil
                and pos.Z ~= nil
            then
                return pos
            end
        end
    end

    -- Then search nested Models one more level.
    for _, child in ipairs(children) do
        if world_inst_class(child) == "Model" then
            pos =
                world_part_pos(
                    child,
                    depth + 1
                )

            if pos then
                return pos
            end
        end
    end

    return nil
end

local function world_name_match(cfg, name)
    if not cfg
        or not name
    then
        return false
    end

    if cfg.names[name] then
        return true
    end

    local function norm(v)
        v =
            string.lower(
                tostring(v or "")
            )

        v =
            string.gsub(
                v,
                "%s+",
                ""
            )

        v =
            string.gsub(
                v,
                "_",
                ""
            )

        v =
            string.gsub(
                v,
                "%-",
                ""
            )

        v =
            string.gsub(
                v,
                "%(%s*clone%s*%)",
                ""
            )

        return v
    end

    local target = norm(name)

    for candidate, _ in pairs(cfg.names) do
        if target == norm(candidate) then
            return true
        end
    end

    return false
end

local function world_local_pos()
    local pos = nil

    pcall(function()
        if rbx
            and type(rbx.local_hrp) == "function"
        then
            local hrp =
                rbx.local_hrp()

            if hrp then
                pos =
                    hrp:get_position()
            end
        end
    end)

    if not pos
        and type(GetMyPosition) == "function"
    then
        pcall(function()
            pos =
                GetMyPosition()
        end)
    end

    return pos
end

local function world_distance_m(a, b)
    if not a or not b then
        return nil
    end

    local dx =
        a.X - b.X

    local dy =
        a.Y - b.Y

    local dz =
        a.Z - b.Z

    return
        math.sqrt(
            dx * dx
            + dy * dy
            + dz * dz
        )
        * 0.28
end

local function world_screen(pos)
    if not pos then
        return nil
    end

    local screen = nil

    pcall(function()
        if rbx
            and type(rbx.world_to_screen) == "function"
        then
            screen =
                rbx.world_to_screen(
                    pos
                )
        elseif aim
            and type(aim.world_to_screen) == "function"
        then
            screen =
                aim.world_to_screen(
                    pos
                )
        end
    end)

    if not screen
        or screen.X == nil
        or screen.Y == nil
        or screen.X == -1
    then
        return nil
    end

    if screen.visible == false then
        return nil
    end

    return screen
end

function FALLEN_WORLD_IS_BODY_BAG_NAME(name)
    local s = string.lower(tostring(name or ""))
    s = string.gsub(s, "%s*%(%s*clone%s*%)%s*$", "")
    s = string.gsub(s, "[%s_%-]", "")

    return
        s == "bodybag"
        or string.find(s, "bodybag", 1, true) ~= nil
end

local function world_refresh_cache(force)
    if S.world_esp_enabled ~= true then
        return
    end

    local now = tick()
    if _G.FALLEN_WORLD_FORCE_RESCAN == true then
        force = true
        _G.FALLEN_WORLD_FORCE_RESCAN = false
    end

    if not force
        and now - WORLD_ESP.last_scan < 1.75
    then
        return
    end

    WORLD_ESP.last_scan = now

    local ws = nil

    pcall(function()
        if rbx
            and type(rbx.workspace) == "function"
        then
            ws =
                rbx.workspace()
        end
    end)

    if not ws then
        return
    end

    for _, folder_name in ipairs({
        "Nodes",
        "Plants",
        "Bases",
        "Drops",
    }) do
        local folder =
            world_find_child(
                ws,
                folder_name
            )

        WORLD_ESP.folders[folder_name] =
            folder
    end

    local entries = {}

    WORLD_ESP.pos_cache = WORLD_ESP.pos_cache or {}
    local pos_cache = WORLD_ESP.pos_cache
    local folder_cache = {}

    local function read_folder_named(folder_key)
        if folder_cache[folder_key] then
            return folder_cache[folder_key]
        end
        local list = {}
        local folder = WORLD_ESP.folders[folder_key]
        if folder and world_inst_valid(folder) then
            for _, model in ipairs(world_children(folder)) do
                local name = world_inst_name(model)
                if name and name ~= "" then
                    local key = nil
                    pcall(function() key = tostring(model.addr or model) end)
                    list[#list + 1] = {
                        inst = model,
                        name = name,
                        key = key,
                        cached_pos = key and pos_cache[key] or nil,
                    }
                end
            end
        end
        folder_cache[folder_key] = list
        return list
    end

    for _, cfg in ipairs(WORLD_RESOURCES) do
        local category_enabled =
            (
                cfg.folder == "Nodes"
                and S.world_node_esp_enabled == true
            )
            or (
                cfg.folder == "Plants"
                and S.world_plant_esp_enabled == true
            )

        if category_enabled and S[cfg.state] == true then
            for _, item in ipairs(read_folder_named(cfg.folder)) do
                if world_name_match(cfg, item.name) then
                    entries[#entries + 1] = {
                        cfg = cfg,
                        inst = item.inst,
                        key = item.key,
                        cached_pos = item.cached_pos,
                    }
                end
            end
        end
    end

    WORLD_ESP.entries = entries

    local base_entries = {}

    if S.world_base_esp_enabled == true
        and world_any_base_enabled()
    then
        local bases =
            WORLD_ESP.folders.Bases

        if bases
            and world_inst_valid(bases)
        then
            for _, base_folder in ipairs(
                world_children(bases)
            ) do
                if #base_entries >= 180 then
                    break
                end

                local base_name =
                    world_inst_name(
                        base_folder
                    )

                if base_name ~= "Loners" then
                    for _, type_folder in ipairs(
                        world_children(base_folder)
                    ) do
                        if #base_entries >= 180 then
                            break
                        end

                        local type_name =
                            world_inst_name(
                                type_folder
                            )

                        if type_name then
                            for _, cfg in ipairs(
                                WORLD_BASE_ITEMS
                            ) do
                                if world_base_enabled(cfg)
                                    and world_name_match(
                                        cfg,
                                        type_name
                                    )
                                then
                                    local found_model = false

                                    for _, model in ipairs(
                                        world_children(type_folder)
                                    ) do
                                        if #base_entries >= 180 then
                                            break
                                        end

                                        if world_inst_class(model) == "Model" then
                                            found_model = true

                                            base_entries[#base_entries + 1] = {
                                                cfg = cfg,
                                                inst = model,
                                            }
                                        end
                                    end

                                    -- Some API/game builds expose the placed object
                                    -- directly as the type folder rather than child Models.
                                    if not found_model
                                        and world_part_pos(type_folder, 0)
                                    then
                                        base_entries[#base_entries + 1] = {
                                            cfg = cfg,
                                            inst = type_folder,
                                        }
                                    end

                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    WORLD_ESP.base_entries =
        base_entries

    -- Dropped items are direct children of Workspace/Drops in the supplied
    -- working ESP. Their instance name is the actual item display name.
    local drop_entries = {}

    if S.world_dropped_esp_enabled == true then
        local drops = WORLD_ESP.folders.Drops

        if drops
            and world_inst_valid(drops)
        then
            for _, model in ipairs(
                world_children(drops)
            ) do
                if #drop_entries >= 260 then
                    break
                end

                local item_name =
                    world_inst_name(model)

                if item_name
                    and item_name ~= ""
                    and not FALLEN_WORLD_IS_BODY_BAG_NAME(item_name)
                then
                    drop_entries[#drop_entries + 1] = {
                        inst = model,
                        name = item_name,
                        transient = true,
                    }
                end
            end
        end
    end

    WORLD_ESP.drop_entries =
        drop_entries

    -- Body Bags can appear either directly in Workspace/Drops or in the
    -- Bases/Loners loot hierarchy used by the supplied working ESP.
    local body_bag_entries = {}
    local body_bag_seen = {}

    if S.world_body_bag_esp_enabled == true then
        local function add_body_bag(inst, name)
            if not inst
                or not world_inst_valid(inst)
            then
                return
            end

            local key = nil
            pcall(function()
                key = tostring(inst.addr or inst)
            end)
            key = key or tostring(inst)

            if body_bag_seen[key] then
                return
            end

            body_bag_seen[key] = true
            body_bag_entries[#body_bag_entries + 1] = {
                inst = inst,
                name = name or "Body Bag",
                transient = true,
            }
        end

        local drops = WORLD_ESP.folders.Drops
        if drops
            and world_inst_valid(drops)
        then
            for _, model in ipairs(world_children(drops)) do
                if #body_bag_entries >= 180 then break end

                local n = world_inst_name(model)
                if FALLEN_WORLD_IS_BODY_BAG_NAME(n) then
                    add_body_bag(model, n)
                end
            end
        end

        local bases = WORLD_ESP.folders.Bases
        local loners = nil

        if bases
            and world_inst_valid(bases)
        then
            loners = world_find_child(bases, "Loners")
        end

        if loners
            and world_inst_valid(loners)
        then
            for _, type_folder in ipairs(world_children(loners)) do
                if #body_bag_entries >= 180 then break end

                local type_name = world_inst_name(type_folder)

                if FALLEN_WORLD_IS_BODY_BAG_NAME(type_name) then
                    local children = world_children(type_folder)
                    local added_child = false

                    for _, model in ipairs(children) do
                        if #body_bag_entries >= 180 then break end

                        if world_part_pos(model, 0) then
                            added_child = true
                            add_body_bag(model, "Body Bag")
                        end
                    end

                    if not added_child
                        and world_part_pos(type_folder, 0)
                    then
                        add_body_bag(type_folder, "Body Bag")
                    end
                end
            end
        end
    end

    WORLD_ESP.body_bag_entries =
        body_bag_entries
end

local function world_load_direct_icon(cfg)
    -- Uses the working M3/M5 behavior:
    -- primary format=original URL + fallback URL chain.
    if not cfg then
        return nil
    end

    local urls = cfg.direct_urls or {}
    if #urls == 0 then
        return nil
    end

    local name = cfg.id
    local st = WORLD_ESP.icons[name]

    if not st then
        st = {
            index = 1,
            handle = nil,
            dead = false,
        }
        WORLD_ESP.icons[name] = st
    end

    if st.dead then
        return nil
    end

    -- M3/M5 behavior: create the current URL handle once, then wait.
    if not st.handle and urls[st.index] then
        local ok, handle = pcall(
            LoadImage,
            urls[st.index]
        )

        if ok then
            st.handle = handle
        end
    end

    -- Only return a handle after the image is actually ready.
    if st.handle
        and Drawing.IsImageReady
        and Drawing.IsImageReady(st.handle)
    then
        return st.handle
    end

    -- M5 fallback chain: if the current URL failed, advance to the next.
    if st.handle
        and Drawing.IsImageFailed
        and Drawing.IsImageFailed(st.handle)
    then
        st.index = st.index + 1
        st.handle = nil

        if not urls[st.index] then
            st.dead = true
        end
    end

    return nil
end

local function world_resolve_icon(cfg)
    return world_load_direct_icon(cfg)
end

function FALLEN_WORLD_ICON_GLOW_COLOR()
    return
        world_color_from_prefix(
            "world_icon_glow"
        )
end

function FALLEN_WORLD_DRAW_ICON_GLOW(
    x,
    y,
    radius,
    alpha_mul
)
    if S.world_icon_glow_enabled ~= true
        or type(DrawCircle) ~= "function"
    then
        return
    end

    local c =
        FALLEN_WORLD_ICON_GLOW_COLOR()

    local strength =
        clamp(
            (tonumber(S.world_icon_glow_strength) or 60) / 100,
            0,
            1
        )

    local spread =
        clamp(
            tonumber(S.world_icon_glow_spread) or 6,
            1,
            20
        )

    if strength <= 0.001
        or (c[4] or 0) <= 0.001
    then
        return
    end

    for layer = 0, 5 do
        local t =
            layer / 5

        local falloff =
            1 - t

        local glow_radius =
            radius
            + t * spread

        local glow_alpha =
            (c[4] or 1)
            * (alpha_mul or 1)
            * strength
            * falloff
            * falloff
            * 0.52

        local thickness =
            1.4
            + falloff * 0.8

        DrawCircle(
            x,
            y,
            glow_radius,
            c[1],
            c[2],
            c[3],
            glow_alpha,
            thickness
        )
    end
end


local function world_draw_icon(
    cfg,
    x,
    y,
    size,
    a
)
    -- Draw icons only for resources that explicitly have icon URLs.
    if not cfg or not cfg.direct_urls or #cfg.direct_urls == 0 then
        return false
    end

    if type(DrawImage) ~= "function" then
        return false
    end

    local handle =
        world_resolve_icon(
            cfg
        )

    -- Do not draw the old ST fallback/ring while the PNG is loading.
    if not handle then
        return false
    end

    size =
        clamp(
            tonumber(size) or 18,
            10,
            48
        )

    local icon_radius =
        size * 0.5
        + 3

    FALLEN_WORLD_DRAW_ICON_GLOW(
        x,
        y,
        icon_radius,
        a
    )

    -- Keep the existing round background/border from the menu,
    -- but only once the actual PNG is ready.
    if type(DrawCircleFilled) == "function"
        and type(DrawCircle) == "function"
    then
        local radius =
            icon_radius

        DrawCircleFilled(
            x,
            y,
            radius,
            0.02,
            0.02,
            0.03,
            0.90 * a
        )

        local border =
            world_color_from_prefix(
                "world_icon_border"
            )

        DrawCircle(
            x,
            y,
            radius,
            border[1],
            border[2],
            border[3],
            0.95
                * a
                * (border[4] or 1),
            1.4
        )
    end

    DrawImage(
        handle,
        x - size * 0.5,
        y - size * 0.5,
        size,
        size,
        1,
        1,
        1,
        a,
        math.max(
            2,
            size * 0.16
        )
    )

    return true
end

local function world_resource_color(cfg)
    if not cfg or not cfg.id then
        return { 1, 1, 1, 1 }
    end

    local prefix =
        world_color_prefix(
            cfg.id
        )

    return
        world_color_from_prefix(
            prefix
        )
end

function FALLEN_DROPPED_ITEM_CLEAN_NAME(name)
    local s = tostring(name or "")

    s = string.gsub(s, "%s*%(%s*[Cc][Ll][Oo][Nn][Ee]%s*%)%s*$", "")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")

    return s
end

FALLEN_KEYCARD_ICON_URLS = {
    ["Yellow Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/d/db/Yellow_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164239&format=png",
    ["Purple Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/18/Purple_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164311&format=png",
    ["Pink Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/1/19/Pink_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164341&format=png",
    ["Red Keycard"] = "https://static.wikia.nocookie.net/fallen-survival-new/images/f/f1/Red_Keycard.webp/revision/latest/scale-to-width-down/55?cb=20250108164415&format=png",
}

FALLEN_KEYCARD_ICON_ALIASES = {
    ["Yellow Keycard"] = "Yellow Keycard",
    ["YellowKeycard"] = "Yellow Keycard",
    ["Yellow Card"] = "Yellow Keycard",

    ["Purple Keycard"] = "Purple Keycard",
    ["PurpleKeycard"] = "Purple Keycard",
    ["Purple Card"] = "Purple Keycard",

    ["Pink Keycard"] = "Pink Keycard",
    ["PinkKeycard"] = "Pink Keycard",
    ["Pink Card"] = "Pink Keycard",

    ["Red Keycard"] = "Red Keycard",
    ["RedKeycard"] = "Red Keycard",
    ["Red Card"] = "Red Keycard",
}

-- Fresh on every script load on purpose. This prevents an old weapon handle
-- (for example P250) from surviving in a shared cache and being reused here.
FALLEN_KEYCARD_ICON_CACHE = {}

function FALLEN_KEYCARD_ICON(name)
    if type(LoadImage) ~= "function" then
        return nil, false
    end

    local raw = FALLEN_DROPPED_ITEM_CLEAN_NAME(name)
    local canonical = FALLEN_KEYCARD_ICON_ALIASES[raw]

    if not canonical then
        return nil, false
    end

    local url = FALLEN_KEYCARD_ICON_URLS[canonical]
    if not url then
        return nil, true
    end

    local st = FALLEN_KEYCARD_ICON_CACHE[canonical]

    if not st then
        st = {
            handle = nil,
            failed = false,
            tried_png = true,
        }
        FALLEN_KEYCARD_ICON_CACHE[canonical] = st

        local ok, handle = pcall(LoadImage, url)
        if ok and handle then
            st.handle = handle
        else
            st.failed = true
        end
    end

    if st.failed then
        return nil, true
    end

    if st.handle and type(IsImageReady) == "function" then
        local ok, ready = pcall(IsImageReady, st.handle)
        if ok and ready == true then
            return st.handle, true
        end
    end

    if st.handle and type(IsImageFailed) == "function" then
        local ok, failed = pcall(IsImageFailed, st.handle)
        if ok and failed == true then
            st.failed = true
            st.handle = nil
            return nil, true
        end
    end

    return nil, true
end

function FALLEN_DROPPED_ITEM_ICON(name)
    local raw = FALLEN_DROPPED_ITEM_CLEAN_NAME(name)

    if raw == "" then
        return nil
    end

    -- Keycards bypass the huge Armor/weapon resolver completely.
    -- This prevents fuzzy aliases or stale weapon handles from ever turning
    -- a card into P250/AK/etc.
    local keycard_handle, is_keycard = FALLEN_KEYCARD_ICON(raw)
    if is_keycard then
        return keycard_handle
    end

    -- Reuse the same massive item/weapon URL table for everything else.
    local handle = nil

    if type(FALLEN_WEAPON_ICON) == "function" then
        handle = FALLEN_WEAPON_ICON(raw)
        if handle then return handle end
    end

    if type(FALLEN_ARMOR_ICON) == "function" then
        handle = FALLEN_ARMOR_ICON(raw)
        if handle then return handle end
    end

    -- A few drop model names carry category prefixes. The weapon resolver
    -- already has aliases, but these extra candidates cover common model names.
    local variants = {
        string.gsub(raw, "^Dropped%s+", ""),
        string.gsub(raw, "^Item%s+", ""),
    }

    for i = 1, #variants do
        local candidate = variants[i]

        if candidate ~= ""
            and candidate ~= raw
        then
            if type(FALLEN_WEAPON_ICON) == "function" then
                handle = FALLEN_WEAPON_ICON(candidate)
                if handle then return handle end
            end

            if type(FALLEN_ARMOR_ICON) == "function" then
                handle = FALLEN_ARMOR_ICON(candidate)
                if handle then return handle end
            end
        end
    end

    return nil
end

function FALLEN_WORLD_DRAW_DYNAMIC_ICON(
    handle,
    x,
    y,
    size,
    alpha
)
    if not handle
        or type(DrawImage) ~= "function"
    then
        return false
    end

    size = clamp(tonumber(size) or 18, 10, 48)
    alpha = clamp(tonumber(alpha) or 1, 0, 1)

    local radius = size * 0.5 + 3

    FALLEN_WORLD_DRAW_ICON_GLOW(
        x,
        y,
        radius,
        alpha
    )

    if type(DrawCircleFilled) == "function"
        and type(DrawCircle) == "function"
    then
        DrawCircleFilled(
            x,
            y,
            radius,
            0.02,
            0.02,
            0.03,
            0.90 * alpha
        )

        local border =
            world_color_from_prefix(
                "world_icon_border"
            )

        DrawCircle(
            x,
            y,
            radius,
            border[1],
            border[2],
            border[3],
            0.95 * alpha * (border[4] or 1),
            1.4
        )
    end

    DrawImage(
        handle,
        x - size * 0.5,
        y - size * 0.5,
        size,
        size,
        1,
        1,
        1,
        alpha,
        math.max(2, size * 0.16)
    )

    return true
end

WORLD_BODY_BAG_ICON_URL =
    "https://fotovssylku.ru/i/54543543-%281%29.fRVHo"

WORLD_BODY_BAG_ICON_RESOLVED_URL =
    WORLD_BODY_BAG_ICON_RESOLVED_URL
    or nil

WORLD_BODY_BAG_ICON_HANDLE =
    WORLD_BODY_BAG_ICON_HANDLE
    or nil

WORLD_BODY_BAG_ICON_FAILED =
    false

function FALLEN_WORLD_BODY_BAG_ICON()
    if WORLD_BODY_BAG_ICON_HANDLE
        and type(IsImageReady) == "function"
    then
        local ok, ready =
            pcall(
                IsImageReady,
                WORLD_BODY_BAG_ICON_HANDLE
            )

        if ok and ready == true then
            return WORLD_BODY_BAG_ICON_HANDLE
        end
    end

    if WORLD_BODY_BAG_ICON_HANDLE
        and type(IsImageFailed) == "function"
    then
        local ok, failed =
            pcall(
                IsImageFailed,
                WORLD_BODY_BAG_ICON_HANDLE
            )

        if ok and failed == true then
            WORLD_BODY_BAG_ICON_FAILED = true
            WORLD_BODY_BAG_ICON_HANDLE = nil
            return nil
        end
    end

    if WORLD_BODY_BAG_ICON_FAILED == true then
        return nil
    end

    if not WORLD_BODY_BAG_ICON_RESOLVED_URL then
        -- Same exact page->image resolver already used by the loader.
        -- Wait until that global helper exists, then resolve this source once.
        if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) ~= "function" then
            return nil
        end

        WORLD_BODY_BAG_ICON_RESOLVED_URL =
            FALLEN_LOADER_RESOLVE_IMAGE_URL(
                WORLD_BODY_BAG_ICON_URL
            )
            or WORLD_BODY_BAG_ICON_URL
    end

    if not WORLD_BODY_BAG_ICON_HANDLE
        and type(LoadImage) == "function"
    then
        local ok, handle =
            pcall(
                LoadImage,
                WORLD_BODY_BAG_ICON_RESOLVED_URL
            )

        if ok and handle then
            WORLD_BODY_BAG_ICON_HANDLE = handle
        else
            WORLD_BODY_BAG_ICON_FAILED = true
            return nil
        end
    end

    return nil
end

function FALLEN_WORLD_GET_ENTRY_POS(entry)
    if not entry or not entry.inst then
        return nil
    end

    if entry.cached_pos then
        return entry.cached_pos
    end

    local key = entry.key
    if not key then
        pcall(function()
            key = tostring(entry.inst.addr or entry.inst)
        end)
        entry.key = key
    end

    WORLD_ESP.pos_cache = WORLD_ESP.pos_cache or {}
    if not entry.transient then
        local cached = key and WORLD_ESP.pos_cache[key]
        if cached then
            entry.cached_pos = cached
            return cached
        end
    end

    if (WORLD_ESP.pos_budget or 0) <= 0 then
        return nil
    end
    WORLD_ESP.pos_budget = (WORLD_ESP.pos_budget or 16) - 1

    if not world_inst_valid(entry.inst) then
        return nil
    end

    local pos = world_part_pos(entry.inst, 0)
    if pos and not entry.transient and key then
        WORLD_ESP.pos_cache_count = (WORLD_ESP.pos_cache_count or 0) + 1
        if WORLD_ESP.pos_cache_count > 1600 then
            WORLD_ESP.pos_cache = {}
            WORLD_ESP.pos_cache_count = 1
        end
        entry.cached_pos = pos
        WORLD_ESP.pos_cache[key] = pos
    elseif pos and entry.transient then
        entry.cached_pos = pos
    end
    return pos
end

function FALLEN_WORLD_DRAW_BODY_BAG(entry, my_pos)
    if S.world_body_bag_esp_enabled ~= true
        or not entry
    then
        return
    end

    local pos = FALLEN_WORLD_GET_ENTRY_POS(entry)
    if not pos then return end

    local dist = world_distance_m(pos, my_pos)
    if not dist then return end

    local max_dist = clamp(tonumber(S.world_max_dist) or 500, 25, 2000)
    if dist > max_dist then return end

    local screen = world_screen(pos)
    if not screen then return end

    local col = world_color_from_prefix("world_color_body_bag")
    local fade = col[4] or 1

    if S.world_fade_distance == true
        and max_dist > 0
    then
        fade = fade * clamp(1 - (dist / max_dist) * 0.78, 0.18, 1)
    end

    local text_y = screen.Y

    if S.world_show_icons == true then
        local handle = FALLEN_WORLD_BODY_BAG_ICON()

        if handle then
            local icon_size = clamp(tonumber(S.world_icon_size) or 18, 10, 48)

            if FALLEN_WORLD_DRAW_DYNAMIC_ICON(
                handle,
                screen.X,
                screen.Y - 18,
                icon_size,
                fade
            ) then
                text_y = screen.Y + 2
            end
        end
    end

    if S.world_show_names == true
        and type(DrawTextWithOutline) == "function"
    then
        DrawTextWithOutline(
            screen.X,
            text_y,
            "Body Bag",
            col[1], col[2], col[3], fade,
            0, 0, 0, fade
        )
    end

    if S.world_show_distance == true
        and type(DrawTextWithOutline) == "function"
    then
        local dy = S.world_show_names == true and 14 or 0

        DrawTextWithOutline(
            screen.X,
            text_y + dy,
            string.format("%.0fm", dist),
            col[1], col[2], col[3], fade,
            0, 0, 0, fade
        )
    end
end

function FALLEN_WORLD_DRAW_DROPPED_ITEM(entry, my_pos)
    if S.world_dropped_esp_enabled ~= true
        or not entry
    then
        return
    end

    local pos = FALLEN_WORLD_GET_ENTRY_POS(entry)
    if not pos then return end

    local dist = world_distance_m(pos, my_pos)
    if not dist then return end

    local max_dist = clamp(tonumber(S.world_max_dist) or 500, 25, 2000)
    if dist > max_dist then return end

    local screen = world_screen(pos)
    if not screen then return end

    local col = world_color_from_prefix("world_color_dropped_item")
    local fade = col[4] or 1

    if S.world_fade_distance == true
        and max_dist > 0
    then
        fade = fade * clamp(1 - (dist / max_dist) * 0.78, 0.18, 1)
    end

    local item_name = FALLEN_DROPPED_ITEM_CLEAN_NAME(entry.name)
    local text_y = screen.Y

    if S.world_show_icons == true then
        local handle = FALLEN_DROPPED_ITEM_ICON(item_name)

        if handle then
            local icon_size = clamp(tonumber(S.world_icon_size) or 18, 10, 48)

            if FALLEN_WORLD_DRAW_DYNAMIC_ICON(
                handle,
                screen.X,
                screen.Y - 18,
                icon_size,
                fade
            ) then
                text_y = screen.Y + 2
            end
        end
    end

    if S.world_show_names == true
        and type(DrawTextWithOutline) == "function"
    then
        DrawTextWithOutline(
            screen.X,
            text_y,
            item_name,
            col[1], col[2], col[3], fade,
            0, 0, 0, fade
        )
    end

    if S.world_show_distance == true
        and type(DrawTextWithOutline) == "function"
    then
        local dy = S.world_show_names == true and 14 or 0

        DrawTextWithOutline(
            screen.X,
            text_y + dy,
            string.format("%.0fm", dist),
            col[1], col[2], col[3], fade,
            0, 0, 0, fade
        )
    end
end

local function world_draw_entry(
    entry,
    my_pos
)
    if not entry
        or not entry.cfg
        or S[entry.cfg.state] ~= true
    then
        return
    end

    if entry.cfg.folder == "Nodes"
        and S.world_node_esp_enabled ~= true
    then
        return
    end

    if entry.cfg.folder == "Plants"
        and S.world_plant_esp_enabled ~= true
    then
        return
    end

    local pos =
        FALLEN_WORLD_GET_ENTRY_POS(
            entry
        )

    if not pos then
        return
    end

    local dist =
        world_distance_m(
            pos,
            my_pos
        )

    if not dist then
        return
    end

    local max_dist =
        clamp(
            tonumber(S.world_max_dist)
            or 500,
            25,
            2000
        )

    if dist > max_dist then
        return
    end

    local screen =
        world_screen(
            pos
        )

    if not screen then
        return
    end

    local fade = 1

    if S.world_fade_distance == true
        and max_dist > 0
    then
        fade =
            1
            - (
                dist
                / max_dist
            )
            * 0.78

        fade =
            clamp(
                fade,
                0.18,
                1
            )
    end

    local cfg =
        entry.cfg

    local col =
        world_resource_color(
            cfg
        )

    fade =
        fade
        * (col[4] or 1)

    local text_y =
        screen.Y

    if S.world_show_icons == true
        and cfg.direct_urls
        and #cfg.direct_urls > 0
    then
        local icon_size =
            clamp(
                tonumber(S.world_icon_size)
                or 18,
                10,
                48
            )

        local icon_drawn =
            world_draw_icon(
                cfg,
                screen.X,
                screen.Y - 18,
                icon_size,
                fade
            )

        if icon_drawn then
            text_y =
                screen.Y + 2
        end
    end

    if S.world_show_names == true
        and type(DrawTextWithOutline) == "function"
    then
        DrawTextWithOutline(
            screen.X,
            text_y,
            cfg.label,
            col[1],
            col[2],
            col[3],
            fade,
            0,
            0,
            0,
            fade
        )
    end

    if S.world_show_distance == true
        and type(DrawTextWithOutline) == "function"
    then
        local dy =
            S.world_show_names == true
            and 14
            or 0

        DrawTextWithOutline(
            screen.X,
            text_y + dy,
            string.format(
                "%.0fm",
                dist
            ),
            col[1],
            col[2],
            col[3],
            fade,
            0,
            0,
            0,
            fade
        )
    end
end

function world_draw_base_entry(
    entry,
    my_pos
)
    if not entry
        or not entry.cfg
        or not world_base_enabled(entry.cfg)
        or S.world_base_esp_enabled ~= true
    then
        return
    end

    local pos =
        FALLEN_WORLD_GET_ENTRY_POS(
            entry
        )

    if not pos then
        return
    end

    local dist =
        world_distance_m(
            pos,
            my_pos
        )

    if not dist then
        return
    end

    local max_dist =
        clamp(
            tonumber(S.world_max_dist)
            or 500,
            25,
            2000
        )

    if dist > max_dist then
        return
    end

    local cfg = entry.cfg
    world_base_ensure_state(cfg)

    local col =
        world_color_from_prefix(
            world_base_color_prefix(
                cfg.id
            )
        )

    local alpha = col[4] or 1

    if S.world_fade_distance == true
        and max_dist > 0
    then
        alpha =
            alpha
            * clamp(
                1
                - (dist / max_dist) * 0.78,
                0.18,
                1
            )
    end

    local screen =
        world_screen(
            pos
        )

    if not screen
        or type(DrawTextWithOutline) ~= "function"
    then
        return
    end

    if S.world_show_names == true then
        DrawTextWithOutline(
            screen.X,
            screen.Y,
            cfg.label,
            col[1] or 1,
            col[2] or 1,
            col[3] or 1,
            alpha,
            0,
            0,
            0,
            alpha
        )
    end

    if S.world_show_distance == true then
        local dy =
            S.world_show_names == true
            and 14
            or 0

        DrawTextWithOutline(
            screen.X,
            screen.Y + dy,
            string.format(
                "%.0fm",
                dist
            ),
            col[1] or 1,
            col[2] or 1,
            col[3] or 1,
            alpha,
            0,
            0,
            0,
            alpha
        )
    end
end

-- =========================================================
-- Visual Grenade
-- Workspace/VFX -> Military Grenade [Model] (DIRECT CHILD ONLY; VFX/VMS ignored)
-- Draws the supplied grenade icon, a 4-second disappearing timer outline,
-- and a screen-space trail following the grenade's real flight path.
-- =========================================================

FALLEN_GRENADE_ICON_URLS =
    FALLEN_GRENADE_ICON_URLS
    or {
        "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Military_Grenade.png/revision/latest/scale-to-width-down/55?cb=20250406121732",
        "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Military_Grenade.png/revision/latest?format=original",
        "https://static.wikia.nocookie.net/fallen-survival-new/images/e/e8/Military_Grenade.png",
    }

FALLEN_GRENADE_FUSE_TIME = 3.0
-- Timer origin is the exact first frame where the thrown grenade is seen as a direct child of Workspace/VFX.
-- Image loading is completely independent from this timestamp.
FALLEN_GRENADE_SPAWN_SYNC = 0.0

function FALLEN_GRENADE_INSTANCE_KEY(inst)
    if not inst then
        return nil
    end

    local key = nil

    pcall(function()
        key = tostring(inst.addr or inst)
    end)

    return key or tostring(inst)
end

function FALLEN_GRENADE_NAME_MATCH(name)
    local s =
        string.lower(
            tostring(name or "")
        )

    s = string.gsub(s, "%s*%(%s*clone%s*%)%s*$", "")
    s = string.gsub(s, "[%s_%-%[%]%(%)]+", "")

    return
        s == "militarygrenade"
        or s == "grenade"
        or string.find(
            s,
            "militarygrenade",
            1,
            true
        ) ~= nil
end

function FALLEN_GRENADE_COLOR()
    return
        world_color_from_prefix(
            "world_color_grenade"
        )
end

function FALLEN_GRENADE_ICON_GET()
    if type(LoadImage) ~= "function" then
        return nil
    end

    local st =
        WORLD_ESP.grenade_icon

    if not st then
        st = {
            index = 1,
            handle = nil,
            dead = false,
        }

        WORLD_ESP.grenade_icon = st
    end

    if st.dead then
        return nil
    end

    -- Reuse the startup-preloaded handle directly. This makes the grenade icon
    -- independent from when the first grenade appears in VFX.
    if not st.handle
        and type(_G.FALLEN_IMAGE_PRELOAD_HANDLES) == "table"
        and FALLEN_GRENADE_ICON_URLS[st.index]
    then
        local preloaded =
            _G.FALLEN_IMAGE_PRELOAD_HANDLES[
                FALLEN_GRENADE_ICON_URLS[st.index]
            ]

        if preloaded then
            st.handle = preloaded
        end
    end

    if not st.handle
        and FALLEN_GRENADE_ICON_URLS[st.index]
    then
        local ok, handle =
            pcall(
                LoadImage,
                FALLEN_GRENADE_ICON_URLS[st.index]
            )

        if ok and handle then
            st.handle = handle
        end
    end

    if st.handle
        and type(IsImageReady) == "function"
    then
        local ok, ready =
            pcall(
                IsImageReady,
                st.handle
            )

        if ok and ready == true then
            return st.handle
        end
    end

    if st.handle
        and type(IsImageFailed) == "function"
    then
        local ok, failed =
            pcall(
                IsImageFailed,
                st.handle
            )

        if ok and failed == true then
            st.index = st.index + 1
            st.handle = nil

            if not FALLEN_GRENADE_ICON_URLS[st.index] then
                st.dead = true
            end
        end
    end

    return nil
end

function FALLEN_GRENADE_SCAN_VFX_ROOT(
    vfx,
    entries,
    seen,
    now
)
    -- IMPORTANT: only direct children of Workspace/VFX count.
    -- Never walk VFX/VMS or any other nested folder/model, otherwise
    -- the held/viewmodel grenade gets picked up as a world grenade.
    if not vfx
        or not world_inst_valid(vfx)
        or #entries >= 96
    then
        return
    end

    for _, inst in ipairs(world_children(vfx)) do
        if #entries >= 96 then
            break
        end

        local class =
            world_inst_class(inst)

        local name =
            world_inst_name(inst)

        -- The real thrown grenade appears as a Model directly under VFX.
        -- Nested VMS contents are intentionally ignored completely.
        if class == "Model"
            and name
            and FALLEN_GRENADE_NAME_MATCH(name)
        then
            local key =
                FALLEN_GRENADE_INSTANCE_KEY(inst)

            if key
                and not seen[key]
            then
                seen[key] = true

                local track =
                    WORLD_ESP.grenade_tracks[key]

                if not track then
                    -- IMPORTANT: this timestamp is created immediately when the
                    -- grenade first exists DIRECTLY in Workspace/VFX. It does
                    -- not depend on icon loading, WorldToScreen or drawing.
                    track = {
                        spawned_at = now,
                        born = now, -- backward-compatible alias
                        last_seen = now,
                        points = {},
                        inst = inst,
                    }

                    WORLD_ESP.grenade_tracks[key] = track
                else
                    if track.spawned_at == nil then
                        track.spawned_at =
                            tonumber(track.born)
                            or now
                    end

                    track.born = track.spawned_at
                    track.last_seen = now
                    track.inst = inst
                end

                entries[#entries + 1] = {
                    inst = inst,
                    key = key,
                    name = name,
                    -- Copy the immutable VFX-spawn timestamp into the entry too.
                    -- Even if the PNG becomes ready a second later, countdown
                    -- progress is already one second into the fuse.
                    spawned_at = track.spawned_at,
                }
            end
        end
    end
end

function FALLEN_GRENADE_REFRESH(force)
    if _G.FALLEN_GRENADE_RESET_TRACKS == true then
        WORLD_ESP.grenade_entries = {}
        WORLD_ESP.grenade_tracks = {}
        WORLD_ESP.grenade_last_scan = -100
        _G.FALLEN_GRENADE_RESET_TRACKS = false
    end

    if _G.FALLEN_GRENADE_FORCE_RESCAN == true then
        force = true
        _G.FALLEN_GRENADE_FORCE_RESCAN = false
    end

    if S.world_grenade_esp_enabled ~= true then
        WORLD_ESP.grenade_entries = {}
        return
    end

    local now = tick()

    if not force
        and now - (WORLD_ESP.grenade_last_scan or -100) < 0.045
    then
        return
    end

    WORLD_ESP.grenade_last_scan = now

    local ws = nil

    pcall(function()
        if rbx
            and type(rbx.workspace) == "function"
        then
            ws = rbx.workspace()
        end
    end)

    if not ws then
        WORLD_ESP.grenade_entries = {}
        return
    end

    local vfx =
        world_find_child(
            ws,
            "VFX"
        )

    WORLD_ESP.folders.VFX = vfx

    if not vfx
        or not world_inst_valid(vfx)
    then
        WORLD_ESP.grenade_entries = {}
        return
    end

    local entries = {}
    local seen = {}

    FALLEN_GRENADE_SCAN_VFX_ROOT(
        vfx,
        entries,
        seen,
        now
    )

    WORLD_ESP.grenade_entries = entries

    for key, track in pairs(WORLD_ESP.grenade_tracks) do
        if not seen[key]
            and now - (track.last_seen or 0) > 0.70
        then
            WORLD_ESP.grenade_tracks[key] = nil
        end
    end
end

function FALLEN_GRENADE_PUSH_TRAIL_POINT(track, pos)
    if not track
        or not pos
    then
        return
    end

    track.points =
        type(track.points) == "table"
        and track.points
        or {}

    local now = tick()
    local points = track.points
    local last = points[#points]
    local push = false

    if not last then
        push = true
    else
        local dx = (pos.X or 0) - (last.x or 0)
        local dy = (pos.Y or 0) - (last.y or 0)
        local dz = (pos.Z or 0) - (last.z or 0)

        local dist =
            math.sqrt(
                dx * dx
                + dy * dy
                + dz * dz
            )

        if dist >= 0.16
            or now - (last.t or 0) >= 0.045
        then
            push = true
        end
    end

    if push then
        points[#points + 1] = {
            x = pos.X or 0,
            y = pos.Y or 0,
            z = pos.Z or 0,
            t = now,
        }
    end

    while #points > 72 do
        table.remove(points, 1)
    end

    -- Keep the recent flight trail, capped for performance.
    while #points > 2
        and now - (points[1].t or now) > 3.85
    do
        table.remove(points, 1)
    end
end

function FALLEN_GRENADE_DRAW_TRAIL(points, alpha_mul)
    if S.world_grenade_trail_enabled ~= true
        or type(DrawLine) ~= "function"
        or type(points) ~= "table"
        or #points < 2
    then
        return
    end

    local color =
        FALLEN_GRENADE_COLOR()

    local base_alpha =
        (color[4] or 1)
        * clamp(
            tonumber(alpha_mul) or 1,
            0,
            1
        )

    local thickness =
        clamp(
            tonumber(S.world_grenade_trail_thickness) or 2.4,
            0.5,
            6
        )

    if base_alpha <= 0.001 then
        return
    end

    local count = #points

    for i = 2, count do
        local a = points[i - 1]
        local b = points[i]

        local pa = nil
        local pb = nil

        pcall(function()
            pa = Vector3(a.x, a.y, a.z)
            pb = Vector3(b.x, b.y, b.z)
        end)

        local sa =
            pa
            and world_screen(pa)
            or nil

        local sb =
            pb
            and world_screen(pb)
            or nil

        if sa and sb then
            local t =
                (i - 1)
                / math.max(1, count - 1)

            -- Tail is almost transparent, head is bright and thicker.
            local fade = t * t

            DrawLine(
                sa.X,
                sa.Y,
                sb.X,
                sb.Y,
                color[1],
                color[2],
                color[3],
                base_alpha
                    * (0.08 + fade * 0.82),
                thickness
                    * (0.55 + t * 0.45)
            )
        end
    end
end

function FALLEN_GRENADE_DRAW_TIMER_RING(
    x,
    y,
    radius,
    remaining,
    alpha_mul
)
    if type(DrawLine) ~= "function" then
        return
    end

    remaining =
        clamp(
            tonumber(remaining) or 0,
            0,
            1
        )

    local color =
        FALLEN_GRENADE_COLOR()

    local alpha_value =
        (color[4] or 1)
        * clamp(
            tonumber(alpha_mul) or 1,
            0,
            1
        )

    if alpha_value <= 0.001 then
        return
    end

    -- Very faint full outline stays under the active countdown.
    if type(DrawCircle) == "function" then
        DrawCircle(
            x,
            y,
            radius,
            color[1],
            color[2],
            color[3],
            alpha_value * 0.13,
            1.15
        )
    end

    if remaining <= 0 then
        return
    end

    local segments = 64
    local active =
        math.floor(
            segments * remaining
        )

    if active <= 0 then
        return
    end

    local start_angle =
        -math.pi * 0.5

    local step =
        (math.pi * 2)
        / segments

    -- Clockwise CS-style fuse ring: circumference disappears as time runs out.
    for i = 1, active do
        local a0 =
            start_angle
            + (i - 1) * step

        local a1 =
            start_angle
            + i * step

        DrawLine(
            x + math.cos(a0) * radius,
            y + math.sin(a0) * radius,
            x + math.cos(a1) * radius,
            y + math.sin(a1) * radius,
            color[1],
            color[2],
            color[3],
            alpha_value,
            2.15
        )
    end
end

function FALLEN_GRENADE_DRAW_ICON(
    handle,
    x,
    y,
    size,
    alpha_mul,
    remaining
)
    if not handle
        or type(DrawImage) ~= "function"
    then
        return false
    end

    size =
        clamp(
            tonumber(size) or 24,
            14,
            58
        )

    alpha_mul =
        clamp(
            tonumber(alpha_mul) or 1,
            0,
            1
        )

    local radius =
        size * 0.5 + 4

    if type(DrawCircleFilled) == "function" then
        DrawCircleFilled(
            x,
            y,
            radius,
            0.018,
            0.020,
            0.026,
            0.92 * alpha_mul
        )
    end

    -- The outline itself is the fuse timer requested by the user.
    FALLEN_GRENADE_DRAW_TIMER_RING(
        x,
        y,
        radius,
        remaining,
        alpha_mul
    )

    DrawImage(
        handle,
        x - size * 0.5,
        y - size * 0.5,
        size,
        size,
        1,
        1,
        1,
        alpha_mul,
        math.max(2, size * 0.12)
    )

    return true
end

function FALLEN_GRENADE_DRAW(entry, my_pos)
    if S.world_grenade_esp_enabled ~= true
        or not entry
        or not world_inst_valid(entry.inst)
    then
        return
    end

    local pos =
        world_part_pos(
            entry.inst,
            0
        )

    if not pos then
        return
    end

    local dist =
        world_distance_m(
            pos,
            my_pos
        )

    if not dist then
        return
    end

    local max_dist =
        clamp(
            tonumber(S.world_max_dist) or 500,
            25,
            2000
        )

    if dist > max_dist then
        return
    end

    local key =
        entry.key
        or FALLEN_GRENADE_INSTANCE_KEY(entry.inst)

    if not key then
        return
    end

    local now = tick()
    local track =
        WORLD_ESP.grenade_tracks[key]

    if not track then
        -- Fallback only. Normally the track is created by the VFX scanner
        -- before this draw function is ever reached. Preserve entry.spawned_at
        -- so rendering can never restart the grenade timer.
        local spawned_at =
            tonumber(entry.spawned_at)
            or now

        track = {
            spawned_at = spawned_at,
            born = spawned_at,
            last_seen = now,
            points = {},
            inst = entry.inst,
        }

        WORLD_ESP.grenade_tracks[key] = track
    end

    if track.spawned_at == nil then
        track.spawned_at =
            tonumber(entry.spawned_at)
            or tonumber(track.born)
            or now
    end

    -- Never move this timestamp forward. The timer belongs to the thrown VFX
    -- instance, not to the moment the image handle becomes ready.
    entry.spawned_at = track.spawned_at
    track.born = track.spawned_at
    track.last_seen = now
    track.inst = entry.inst

    FALLEN_GRENADE_PUSH_TRAIL_POINT(
        track,
        pos
    )

    local color =
        FALLEN_GRENADE_COLOR()

    local fade =
        color[4] or 1

    if S.world_fade_distance == true
        and max_dist > 0
    then
        fade =
            fade
            * clamp(
                1 - (dist / max_dist) * 0.78,
                0.18,
                1
            )
    end

    -- Trail is intentionally drawn first so the icon always stays above it.
    FALLEN_GRENADE_DRAW_TRAIL(
        track.points,
        fade
    )

    local screen =
        world_screen(pos)

    if not screen then
        return
    end

    -- Fuse progress is calculated BEFORE touching the image handle.
    -- Therefore a slow PNG load can never restart or delay the 4-second timer.
    local spawned_at =
        tonumber(track.spawned_at)
        or tonumber(entry.spawned_at)
        or tonumber(track.born)
        or now

    local elapsed =
        math.max(
            0,
            now - spawned_at
        )

    local remaining =
        clamp(
            1
            - elapsed
                / FALLEN_GRENADE_FUSE_TIME,
            0,
            1
        )

    local handle =
        FALLEN_GRENADE_ICON_GET()

    if not handle then
        return
    end

    local icon_size =
        clamp(
            (tonumber(S.world_icon_size) or 18) + 6,
            18,
            58
        )

    FALLEN_GRENADE_DRAW_ICON(
        handle,
        screen.X,
        screen.Y - 24,
        icon_size,
        fade,
        remaining
    )
end

local function world_esp_tick()
    local world_active =
        S.world_esp_enabled == true

    local grenade_active =
        S.world_grenade_esp_enabled == true

    if _G.FallenMenuReady ~= true
        or (
            not world_active
            and not grenade_active
        )
    then
        return
    end

    if world_active then
        WORLD_ESP.pos_budget = 16
        world_refresh_cache(false)
    end

    if grenade_active then
        FALLEN_GRENADE_REFRESH(false)
    end

    local my_pos =
        world_local_pos()

    if not my_pos then
        return
    end

    if world_active then
        for _, entry in ipairs(
            WORLD_ESP.entries
        ) do
            world_draw_entry(
                entry,
                my_pos
            )
        end

        for _, entry in ipairs(
            WORLD_ESP.base_entries
        ) do
            world_draw_base_entry(
                entry,
                my_pos
            )
        end

        for _, entry in ipairs(
            WORLD_ESP.drop_entries or {}
        ) do
            FALLEN_WORLD_DRAW_DROPPED_ITEM(
                entry,
                my_pos
            )
        end

        for _, entry in ipairs(
            WORLD_ESP.body_bag_entries or {}
        ) do
            FALLEN_WORLD_DRAW_BODY_BAG(
                entry,
                my_pos
            )
        end
    end

    if grenade_active then
        for _, entry in ipairs(
            WORLD_ESP.grenade_entries or {}
        ) do
            FALLEN_GRENADE_DRAW(
                entry,
                my_pos
            )
        end
    end
end

hooks.on_render(function()
    local ok, err =
        pcall(
            world_esp_tick
        )

    if not ok then
        WORLD_ESP.last_error_at =
            WORLD_ESP.last_error_at
            or 0

        if tick() - WORLD_ESP.last_error_at > 2 then
            WORLD_ESP.last_error_at = tick()

            warn(
                SYS
                .. "Resource ESP: "
                .. tostring(err)
            )
        end
    end
end)


-- =========================================================
-- Configs management (source-style content page)
-- =========================================================

function FALLEN_CONFIGS.anim_step()
    local now = tick()

    if A.config_last_t == nil then
        A.config_last_t = now
    end

    local dt =
        clamp(
            now - A.config_last_t,
            0,
            0.05
        )

    A.config_last_t = now

    local target =
        A.config_open
        and 1
        or 0

    local speed =
        target > (A.config_anim or 0)
        and 10
        or 8

    A.config_anim =
        exp_chase(
            A.config_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.config_anim or 0) < 0.018
    then
        A.config_anim = 0
    elseif target == 1
        and (A.config_anim or 0) > 0.992
    then
        A.config_anim = 1
    end

    return
        clamp(
            A.config_anim or 0,
            0,
            1
        )
end

function FALLEN_CONFIGS.button(
    mx,
    my,
    clicked,
    x,
    y,
    w,
    h,
    label,
    danger
)
    local hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            h
        )

    local bg

    if danger then
        bg =
            hot
            and { 0.34, 0.105, 0.115, 1 }
            or { 0.245, 0.082, 0.092, 1 }
    else
        bg =
            hot
            and C.button_hovered
            or C.button
    end

    rounded_fill(
        x,
        y,
        w,
        h,
        7,
        bg
    )

    centered_text(
        x + w * 0.5,
        y + 9,
        label,
        danger
            and { 1.0, 0.72, 0.74, 1 }
            or C.text
    )

    return
        clicked
        and hot
end

-- The supplied C++ Neverlose sample only paints a Save button; it contains
-- no config manager. This source-style page keeps Fallen's real config IO.
-- It uses the original sample's 690x500 layout, 2-column group boxes,
-- 6px rounding, palette, and item spacing without the old drop-down.
-- Compact Neverlose-style presets dropdown. It uses the existing config IO
-- and image-loader handles shared by the rest of Fallen-lua.
local FALLEN_PRESET_ROW_HOVER = {}
local function fallen_presets_hover(key, hot, dt)
    local old = FALLEN_PRESET_ROW_HOVER[key] or 0
    local value = exp_chase(old, hot and 1 or 0, 15, dt)
    FALLEN_PRESET_ROW_HOVER[key] = value
    return value
end

local function fallen_presets_icon(kind, x, y, color)
    local c = color or C.text_dim
    if kind == "cloud" then
        circle_fill(x + 4, y + 8, 3.7, c)
        circle_fill(x + 9, y + 5, 4.8, c)
        circle_fill(x + 15, y + 8, 3.8, c)
        line(x + 4, y + 11, x + 15, y + 11, c, 2)
    elseif kind == "search" then
        circle(x + 6, y + 6, 4.2, c, 1.4)
        line(x + 9, y + 9, x + 14, y + 14, c, 1.5)
    elseif kind == "upload" then
        line(x + 8, y + 3, x + 8, y + 12, c, 1.5)
        line(x + 4, y + 7, x + 8, y + 3, c, 1.5)
        line(x + 8, y + 3, x + 12, y + 7, c, 1.5)
        line(x + 3, y + 12, x + 3, y + 15, c, 1.2)
        line(x + 3, y + 15, x + 13, y + 15, c, 1.2)
        line(x + 13, y + 15, x + 13, y + 12, c, 1.2)
    elseif kind == "sort" then
        line(x + 3, y + 5, x + 10, y + 5, c, 1)
        line(x + 3, y + 8, x + 8, y + 8, c, 1)
        line(x + 3, y + 11, x + 6, y + 11, c, 1)
        line(x + 13, y + 4, x + 13, y + 12, c, 1)
        line(x + 10, y + 9, x + 13, y + 12, c, 1)
        line(x + 13, y + 12, x + 16, y + 9, c, 1)
    elseif kind == "save" then
        rounded_outline(x + 3, y + 2, 13, 13, 2, c, 1, C.frame_inactive)
        line(x + 7, y + 3, x + 7, y + 8, c, 1)
        line(x + 7, y + 8, x + 13, y + 8, c, 1)
        line(x + 6, y + 12, x + 13, y + 12, c, 1)
    elseif kind == "load" then
        fallen_presets_icon("cloud", x, y, c)
    end
end

-- These are the SAME preloaded image handles as the top Save button and
-- the function-search overlay. No new remote URLs are required.
local function fallen_preset_shared_icon(kind, x, y, size, color)
    local getter = kind == "save" and FALLEN_SAVE_ICON_GET
        or kind == "search" and FALLEN_SEARCH_ICON_GET
    local img = type(getter) == "function" and getter() or nil
    if img and type(DrawImage) == "function" then
        pcall(DrawImage, img,
            FALLEN_UI_X(x), FALLEN_UI_Y(y),
            FALLEN_UI_LEN(size), FALLEN_UI_LEN(size),
            1, 1, 1, MENU_RENDER_ALPHA, 0)
    elseif kind ~= "save" then
        -- Search has a line-drawn fallback. Save keeps its original image,
        -- instead of temporarily displaying a different diskette symbol.
        fallen_presets_icon(kind, x, y, color)
    end
end

local function fallen_presets_sorted()
    local config = FALLEN_CONFIGS.CONFIG
    local sorted = {}
    local query = tostring(A.config_search_query or ""):lower()
    for _, name in ipairs(config.list) do
        if query == "" or tostring(name):lower():find(query, 1, true) then
            sorted[#sorted + 1] = name
        end
    end
    local mode = A.config_sort_mode or "recent"
    if mode == "alphabetic" then
        table.sort(sorted, function(a,b) return a:lower() < b:lower() end)
    else
        local rank = {}
        local sequence = mode == "modified" and FALLEN_CONFIGS.recent()
            or FALLEN_CONFIGS.created()
        for i, name in ipairs(sequence) do rank[name] = i end
        table.sort(sorted, function(a,b)
            local ai, bi = rank[a] or 100000, rank[b] or 100000
            if ai == bi then return a:lower() < b:lower() end
            return ai < bi
        end)
    end
    return sorted
end

function FALLEN_CONFIGS.draw_page(mx, my, clicked, lmb, wx, wy)
    local fade = FALLEN_CONFIGS.anim_step()
    if fade <= 0.006 then return end
    local old_alpha = MENU_RENDER_ALPHA
    MENU_RENDER_ALPHA = old_alpha * fade
    local active = A.config_open and fade > 0.82
    local now = tick()
    local last = A.config_preset_last or now
    local dt = clamp(now - last, 0, 0.05)
    A.config_preset_last = now
    -- No placeholder label when no preset is selected; keep an icon-only anchor.
    local selected_title = tostring(A.config_selected
        or FALLEN_CONFIGS.CONFIG.loaded_name or "")
    if #selected_title > 35 then
        selected_title = selected_title:sub(1,35)
    end
    local selected_w = 0
    for i=1,#selected_title do
        local ch = selected_title:sub(i,i)
        if ch=="i" or ch=="l" or ch=="I" or ch=="1" then
            selected_w=selected_w+4
        elseif ch=="W" or ch=="M" or ch=="w" or ch=="m" then
            selected_w=selected_w+9
        elseif ch==" " or ch=="." or ch=="_" then
            selected_w=selected_w+5
        else
            selected_w=selected_w+7
        end
    end
    local anchor_w=clamp(38+selected_w,38,390)
    local ui_clicked = clicked and active and not
        hover(mx, my, wx+190, wy+18, anchor_w,29)

    local px, py, pw = wx + 190, wy + 52, 249
    local ink = {0.93, 0.94, 0.97, 1}
    local muted = {0.55, 0.56, 0.61, 1}
    local azure = {0.34, 0.48, 0.99, 1}
    local surface = {0.076, 0.079, 0.105, 1}
    local panel = {0.064, 0.068, 0.086, 1}
    local row_fill = {0.083, 0.086, 0.110, 1}
    local rim = {0.17, 0.18, 0.225, 1}
    local consumed = false
    -- Collect one hover hint and draw it LAST, above the dropdown and rows.
    local tooltip_key, tooltip_label
    local function config_tooltip(key, label, hot)
        if hot and active and not A.config_row_menu
            and not A.config_sort_open then
            tooltip_key = key
            tooltip_label = label
        end
    end

    -- Each preset has its own Save icon. Close via the header/outside click.
    -- The toolbar only offers Paste and Add; no redundant Close arrow.
    local toolbar = {
        {"paste", px + pw - 51},
        {"add", px + pw - 25},
    }
    local tool_labels = {
        paste = "Paste",
        add = "Create config",
    }
    for _, tool in ipairs(toolbar) do
        local kind, tx = tool[1], tool[2]
        local tool_w = 22
        local hot = hover(mx, my, tx, py + 6, tool_w, 23)
        config_tooltip("toolbar-" .. kind, tool_labels[kind], hot)
        if ui_clicked and hot and not consumed then
            consumed = true
            A.config_row_menu = nil
            A.config_sort_open = false
            if kind == "paste" then
                FALLEN_CONFIGS.paste()
            elseif kind == "add" then
                local existing = {}
                for _, name in ipairs(FALLEN_CONFIGS.CONFIG.list) do
                    existing[name] = true
                end
                local name, num = "Unnamed", 2
                while existing[name] do
                    name = "Unnamed_" .. tostring(num)
                    num = num + 1
                end
                if FALLEN_CONFIGS.save(name) then
                    A.config_edit_name = name
                    A.config_input_buffer = name
                    A.config_list_scroll = 0
                    A.config_search_query = ""
                    FALLEN_CONFIGS.input_focus(true, "rename")
                end
            end
        end
    end

    if A.config_commit_pending then
        local old = A.config_edit_name
        local newname = A.config_input_buffer
        if old and newname and newname ~= "" and old ~= newname then
            FALLEN_CONFIGS.rename(old, newname)
        end
        A.config_commit_pending = false
        A.config_edit_name = nil
    end

    local items = fallen_presets_sorted()
    local row_h, row_origin = 34, 78
    -- Nine visible rows fit inside the original 500px menu; additional
    -- entries are scrolled, never split into pages or a Profiles footer.
    local max_rows = 9
    local visible_count = math.min(#items, max_rows)
    local target_h = row_origin + visible_count * row_h + 11
    if #items == 0 and (A.config_search_query or "") ~= "" then
        target_h = 113
    end
    local popup_h = 131
    if A.config_row_menu or (A.config_row_menu_anim or 0) > 0.01 then
        local popup_y = clamp(
            (A.config_row_menu_y or (py+row_origin)) + 25,
            py+72, py+WIN_H-(py-wy)-popup_h-17)
        target_h = math.max(target_h, popup_y-py+popup_h+15)
    end
    if A.config_sort_open or (A.config_sort_anim or 0) > 0.01 then
        target_h = math.max(target_h, 71+79+15)
    end
    if A.config_preset_height == nil or fade < 0.09 then
        A.config_preset_height = target_h
    end
    A.config_preset_height = exp_chase(
        A.config_preset_height, target_h, 13.5, dt)
    if math.abs(A.config_preset_height - target_h) < 0.2 then
        A.config_preset_height = target_h
    end
    local ph = A.config_preset_height
    -- One ring + one inner fill; never paint the center twice during fade.
    rounded_outline(px-1, py-1, pw+2, ph+2, 9, rim, 1, panel)
    line(px+9, py+36, px+pw-9, py+36, C.divider, 1)

    -- Presets header with the supplied cloud image and two compact actions.
    rounded_fill(px+8, py+5, 91, 26, 6, {0.108, 0.113, 0.154, 1})
    local presets_cloud = FALLEN_PRESETS_CLOUD_ICON_GET()
    if presets_cloud and type(DrawImage) == "function" then
        pcall(DrawImage, presets_cloud,
            FALLEN_UI_X(px+13), FALLEN_UI_Y(py+9),
            FALLEN_UI_LEN(19), FALLEN_UI_LEN(19),
            1, 1, 1, MENU_RENDER_ALPHA, 2)
    end
    text(px+36, py+12, "Presets", azure)
    for _, tool in ipairs(toolbar) do
        local kind, tx = tool[1], tool[2]
        local tool_w = 22
        local hot = hover(mx, my, tx, py+6, tool_w, 23)
        if hot then
            rounded_fill(tx, py+6, tool_w, 23, 5, {0.15,0.16,0.20,1})
        end
        if kind == "paste" then
            -- Square Paste glyph, no label: the hover hint supplies its name.
            rounded_outline(tx+5, py+11, 12, 12, 2,
                hot and ink or muted, 1, panel)
            line(tx+8,py+13,tx+12,py+13,hot and ink or muted,1)
            line(tx+8,py+16,tx+14,py+16,hot and ink or muted,1)
            line(tx+8,py+19,tx+13,py+19,hot and ink or muted,1)
        elseif kind == "add" then
            centered_text(tx+11,py+10,"+",hot and ink or muted)
        end
    end

    -- Search icon is reused from the main function search image loader.
    local sx, sy, sw, sh = px+10, py+42, pw-46, 27
    local search_hot = hover(mx,my,sx,sy,sw,sh)
    local editing_search = A.config_input_focus
        and A.config_input_mode == "search"
    rounded_outline(sx,sy,sw,sh,5,
        editing_search and azure or rim,1,surface)
    fallen_preset_shared_icon("search",sx+8,sy+6,15,muted)
    local q = tostring(A.config_search_query or "")
    local query_display = q ~= "" and q or "Search"
    if #query_display > 20 then
        query_display = query_display:sub(1,20)
    end
    local input_cursor = editing_search and math.floor(now*2)%2 == 0
    text(sx+29,sy+8,query_display .. (input_cursor and "|" or ""),
        q == "" and muted or ink)
    local sort_x,sort_y = px+pw-33,sy
    local sort_hot = hover(mx,my,sort_x,sort_y,23,sh)
    config_tooltip("toolbar-sort", "Sort", sort_hot)
    if sort_hot then rounded_fill(sort_x,sort_y,23,sh,5,row_fill) end
    fallen_presets_icon("sort",sort_x+2,sort_y+6,sort_hot and ink or muted)
    if ui_clicked and not consumed and search_hot then
        A.config_row_menu=nil
        A.config_sort_open=false
        FALLEN_CONFIGS.input_focus(true,"search")
        consumed=true
    elseif ui_clicked and not consumed and sort_hot then
        A.config_sort_open=not A.config_sort_open
        A.config_row_menu=nil
        FALLEN_CONFIGS.input_focus(false)
        consumed=true
    end

    A.config_sort_anim = exp_chase(A.config_sort_anim or 0,
        A.config_sort_open and 1 or 0, 14, dt)
    A.config_row_menu_anim = exp_chase(A.config_row_menu_anim or 0,
        A.config_row_menu and 1 or 0, 14, dt)

    -- No page counter and no bottom bar. An unobtrusive scroll track is
    -- used only when there are more than nine configs.
    local max_scroll = math.max(0, #items-max_rows)
    local scroll = clamp(math.floor(A.config_list_scroll or 0),0,max_scroll)
    A.config_list_scroll = scroll
    if max_scroll > 0 and active and not A.config_input_focus
        and hover(mx,my,px,py,pw,ph) then
        local up_now = key_down(0x26)
        local down_now = key_down(0x28)
        if up_now and not A.config_preset_up_prev then
            scroll = math.max(0, scroll-1)
        end
        if down_now and not A.config_preset_down_prev then
            scroll = math.min(max_scroll,scroll+1)
        end
        A.config_preset_up_prev = up_now
        A.config_preset_down_prev = down_now
        A.config_list_scroll = scroll
    else
        A.config_preset_up_prev = false
        A.config_preset_down_prev = false
    end

    A.config_preset_row_fade = A.config_preset_row_fade or {}
    A.config_preset_row_y = A.config_preset_row_y or {}
    for i=1,visible_count do
        local name = items[scroll+i]
        if name then
            local rx, rw = px+10, pw-20
            local desired_y = py+row_origin+(i-1)*row_h
            local previous_y = A.config_preset_row_y[name]
            local ry = previous_y and exp_chase(previous_y,desired_y,17,dt)
                or desired_y+6
            A.config_preset_row_y[name] = ry
            local old_visible = A.config_preset_row_fade[name] or 0
            local row_fade = exp_chase(old_visible,1,14,dt)
            A.config_preset_row_fade[name] = row_fade
            -- Keep the last row inside the expanding dropdown. Its opacity
            -- increases as the container creates room for it.
            local room = clamp((ph-(ry-py+row_h-3))/10,0,1)
            local row_alpha = row_fade*room
            if row_alpha > 0.002 then
                local is_selected = A.config_selected==name
                local hot = hover(mx,my,rx,ry,rw,row_h-3) and room > 0.85
                local hov = fallen_presets_hover("preset-"..name,hot,dt)
                local save_alpha=MENU_RENDER_ALPHA
                MENU_RENDER_ALPHA=save_alpha*row_alpha
                rounded_outline(rx,ry,rw,row_h-3,5,
                    is_selected and azure or rim,1,row_fill)
                if hov>0.002 then
                    MENU_RENDER_ALPHA=save_alpha*row_alpha*hov*0.4
                    rounded_fill(rx+1,ry+1,rw-2,row_h-5,4,
                        {0.18,0.19,0.25,1})
                    MENU_RENDER_ALPHA=save_alpha*row_alpha
                end
                local is_renaming = A.config_edit_name==name
                    and A.config_input_focus
                    and A.config_input_mode=="rename"
                local display_name = is_renaming
                    and (A.config_input_buffer or "") or name
                if #display_name>17 then
                    display_name=display_name:sub(1,15)..".."
                end
                if is_renaming and math.floor(now*2)%2==0 then
                    display_name=display_name.."|"
                end
                text(rx+10,ry+10,display_name,
                    is_selected and ink or muted)
                    local more_x=rx+rw-47
                    local more_hot=hover(mx,my,more_x,ry+4,22,23)
                    local load_x=rx+rw-24
                    local load_hot=hover(mx,my,load_x,ry+4,22,23)
                    local loaded=FALLEN_CONFIGS.CONFIG.loaded_name==name
                    config_tooltip("row-more-" .. name, "Options", more_hot)
                    config_tooltip("row-action-" .. name,
                        loaded and "Save" or "Load", load_hot)
                    if more_hot or load_hot then
                        rounded_fill(more_hot and more_x or load_x,
                            ry+4,22,23,5,{0.14,0.145,0.19,1})
                    end
                    centered_text(more_x+11,ry+7,"...",more_hot and ink or muted)
                    if loaded then
                        fallen_preset_shared_icon("save",load_x+4,ry+8,14,
                            load_hot and azure or muted)
                    else
                        fallen_presets_icon("load",load_x+2,ry+7,
                            load_hot and azure or muted)
                    end
                    if ui_clicked and not consumed and not A.config_sort_open
                        and not A.config_row_menu and room > 0.85 then
                        if more_hot then
                            A.config_row_menu=name
                            A.config_row_menu_last_name=name
                            A.config_row_menu_y=ry
                            FALLEN_CONFIGS.input_focus(false)
                            consumed=true
                        elseif load_hot then
                            if loaded then
                                FALLEN_CONFIGS.save(name)
                            else
                                FALLEN_CONFIGS.load(name)
                            end
                            consumed=true
                        elseif hot then
                            if is_selected and A.config_last_row_click==name
                                and now-(A.config_last_row_click_t or 0)<0.45 then
                                A.config_edit_name=name
                                A.config_input_buffer=name
                                FALLEN_CONFIGS.input_focus(true,"rename")
                            else
                                A.config_selected=name
                                A.config_input_buffer=name
                                FALLEN_CONFIGS.input_focus(false)
                            end
                            A.config_last_row_click=name
                            A.config_last_row_click_t=now
                            consumed=true
                        end
                    end
                MENU_RENDER_ALPHA=save_alpha
            end
        end
    end
    if #items==0 and target_h > 90 then
        local save_alpha=MENU_RENDER_ALPHA
        local room=clamp((ph-99)/10,0,1)
        MENU_RENDER_ALPHA=save_alpha*room
        centered_text(px+pw/2,py+89,"No matching presets",muted)
        MENU_RENDER_ALPHA=save_alpha
    end

    if max_scroll>0 then
        local scroll_top=py+row_origin+2
        local scroll_h=visible_count*row_h-8
        local marker_h=math.max(24,scroll_h*visible_count/#items)
        local marker_y=scroll_top+(scroll_h-marker_h)*scroll/max_scroll
        rounded_fill(px+pw-6,scroll_top,2,scroll_h,1,rim)
        rounded_fill(px+pw-6,marker_y,2,marker_h,1,muted)
        -- Clicking the track scrolls instead of switching pages.
        if ui_clicked and not consumed
            and hover(mx,my,px+pw-13,scroll_top,13,scroll_h) then
            local ratio=clamp((my-scroll_top)/scroll_h,0,1)
            A.config_list_scroll=math.floor(max_scroll*ratio+0.5)
            consumed=true
        end
    end

    -- Keep both popup menus consistent with the main dropdown fade.
    if A.config_sort_open or (A.config_sort_anim or 0)>0.01 then
        local saved_alpha=MENU_RENDER_ALPHA
        local dx,dy,dw,dh=sort_x-103,sort_y+29,126,79
        local sort_room=clamp((ph-((dy-py)+dh+2))/10,0,1)
        local sort_alpha=(A.config_sort_anim or 0)*sort_room
        MENU_RENDER_ALPHA=saved_alpha*sort_alpha
        if sort_alpha > 0.008 then
        rounded_outline(dx,dy,dw,dh,6,rim,1,panel)
        local options={
            {"Newest First","recent"},
            {"Recently Modified","modified"},
            {"Alphabetical","alphabetic"},
        }
        for i,opt in ipairs(options) do
            local oy=dy+3+(i-1)*25
            local hot=hover(mx,my,dx+4,oy,dw-8,23)
            if hot then rounded_fill(dx+4,oy,dw-8,23,4,row_fill) end
            text(dx+9,oy+7,opt[1],hot and ink or muted)
            if ui_clicked and A.config_sort_open
                and sort_alpha > 0.95 and hot then
                A.config_sort_mode=opt[2]
                A.config_sort_open=false
                A.config_list_scroll=0
                consumed=true
            end
        end
        end -- sort visible
        MENU_RENDER_ALPHA=saved_alpha
    end
    if A.config_row_menu or (A.config_row_menu_anim or 0)>0.01 then
        local saved_alpha=MENU_RENDER_ALPHA
        local name=A.config_row_menu or A.config_row_menu_last_name
        local mx0=px+pw-135
        local yy=A.config_row_menu_y or (py+row_origin)
        local mh=131
        local my0=clamp(yy+25,py+72,
            py+WIN_H-(py-wy)-mh-17)
        local menu_room=clamp((ph-((my0-py)+mh+2))/10,0,1)
        local menu_alpha=(A.config_row_menu_anim or 0)*menu_room
        MENU_RENDER_ALPHA=saved_alpha*menu_alpha
        if menu_alpha>0.008 then
        rounded_outline(mx0,my0,126,mh,6,rim,1,panel)
        local menuopts={"Rename","Reload","Duplicate","Delete","Share"}
        for i,word in ipairs(menuopts) do
            local ay=my0+3+(i-1)*25
            local hot=hover(mx,my,mx0+4,ay,118,24)
            if hot then rounded_fill(mx0+4,ay,118,24,4,row_fill) end
            text(mx0+11,ay+7,word,
                word=="Delete" and {0.97,0.55,0.58,1} or (hot and ink or muted))
            if ui_clicked and A.config_row_menu
                and menu_alpha > 0.95 and hot then
                if word=="Rename" then
                    A.config_edit_name=name
                    A.config_input_buffer=name
                    FALLEN_CONFIGS.input_focus(true,"rename")
                elseif word=="Reload" then
                    FALLEN_CONFIGS.load(name)
                elseif word=="Duplicate" then
                    FALLEN_CONFIGS.duplicate(name)
                elseif word=="Delete" then
                    FALLEN_CONFIGS.delete(name)
                elseif word=="Share" then
                    FALLEN_CONFIGS.share(name)
                end
                A.config_row_menu=nil
                consumed=true
            end
        end
        end -- context menu visible
        MENU_RENDER_ALPHA=saved_alpha
    end
    if ui_clicked and not consumed then
        if A.config_row_menu then
            A.config_row_menu=nil
        elseif A.config_sort_open then
            A.config_sort_open=false
        elseif not hover(mx,my,px,py,pw,ph) then
            A.config_open=false
            FALLEN_CONFIGS.input_focus(false)
        elseif A.config_input_focus and A.config_input_mode=="search"
            and not hover(mx,my,sx,sy,sw,sh) then
            FALLEN_CONFIGS.input_focus(false)
        end
    end
    -- Small Neverlose-style icon hints, drawn above all preset controls.
    -- No reserved layout space and no clickable, invisible tooltip regions.
    if not active then
        tooltip_key = nil
    end
    if tooltip_key ~= A.config_tooltip_key then
        A.config_tooltip_key = tooltip_key
        A.config_tooltip_since = now
        A.config_tooltip_alpha = 0
    end
    local elapsed = now - (A.config_tooltip_since or now)
    local show_hint = tooltip_key ~= nil and elapsed >= 0.20
    A.config_tooltip_alpha = exp_chase(
        A.config_tooltip_alpha or 0, show_hint and 1 or 0, 18, dt)
    local hint_alpha = A.config_tooltip_alpha or 0
    if tooltip_label and hint_alpha > 0.012 then
        local tw = math.max(42, #tooltip_label * 7 + 16)
        local th = 24
        local tx = clamp(mx + 12, wx + 8, wx + WIN_W - tw - 8)
        local ty = clamp(my - th - 12, wy + 8, wy + WIN_H - th - 8)
        MENU_RENDER_ALPHA = old_alpha * fade * hint_alpha
        rounded_outline(tx, ty, tw, th, 5,
            {0.25, 0.26, 0.32, 1}, 1, {0.067, 0.071, 0.094, 1})
        text(tx + 8, ty + 7, tooltip_label, ink)
    end
    MENU_RENDER_ALPHA=old_alpha
end

-- =========================================================
-- Menu appearance helpers
-- =========================================================

function FALLEN_POPUP_GLOW(
    x,
    y,
    w,
    h,
    radius,
    strength
)
    -- All slide-out settings panels and dropdown menus share the same
    -- thin, neutral gray outline as the toggle switches (no blue glow).
    -- Drawn before the popup surface: the caller fills the center, so
    -- only a 1px rim remains visible along the rounded perimeter.
    if (tonumber(w) or 0) <= 0 or (tonumber(h) or 0) <= 0 then return end
    local r = math.max(1, tonumber(radius) or 7)
    local opacity = clamp(tonumber(strength) or 1, 0, 1)
    rounded_fill(x - 1, y - 1, w + 2, h + 2, r + 1,
        { 0.16, 0.16, 0.17, opacity })
end


FALLEN_MENU_GRADIENT_TEXTURE =
    FALLEN_MENU_GRADIENT_TEXTURE
    or {
        -- Front texture is always kept alive while a new color texture loads.
        -- This prevents the Gradient menu from disappearing for a frame.
        handle = nil,
        key = nil,

        pending_handle = nil,
        pending_key = nil,
        pending_slot = nil,

        active_slot = 1,
        last_build = 0,

        path_a = "C:\\blueberry\\scripts\\fallen_menu_gradient_a.bmp",
        path_b = "C:\\blueberry\\scripts\\fallen_menu_gradient_b.bmp",
    }

function FALLEN_MENU_GRADIENT_COLOR(prefix)
    local r, g, b =
        hsv_to_rgb(
            tonumber(S[prefix .. "_h"]) or 0,
            tonumber(S[prefix .. "_s"]) or 0,
            tonumber(S[prefix .. "_v"]) or 1
        )

    return {
        clamp(r, 0, 1),
        clamp(g, 0, 1),
        clamp(b, 0, 1),
        1,
    }
end

function FALLEN_GRADIENT_BYTE(v)
    return
        math.floor(
            clamp(v or 0, 0, 1)
            * 255
            + 0.5
        )
end

function FALLEN_GRADIENT_U16_LE(v)
    v = math.floor(v or 0)

    return string.char(
        v % 256,
        math.floor(v / 256) % 256
    )
end

function FALLEN_GRADIENT_U32_LE(v)
    v = math.floor(v or 0)

    return string.char(
        v % 256,
        math.floor(v / 256) % 256,
        math.floor(v / 65536) % 256,
        math.floor(v / 16777216) % 256
    )
end

function FALLEN_GRADIENT_BUILD_BMP(a, b)
    -- Small texture is enough because DrawImage scales it smoothly.
    -- 96x96 also keeps regeneration cheap while dragging a color picker.
    local w = 96
    local h = 96
    local row_bytes = w * 3
    local row_pad = (4 - (row_bytes % 4)) % 4
    local image_size = (row_bytes + row_pad) * h
    local file_size = 54 + image_size

    local chunks = {}

    chunks[#chunks + 1] = "BM"
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(file_size)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U16_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U16_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(54)

    -- BITMAPINFOHEADER
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(40)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(w)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(h)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U16_LE(1)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U16_LE(24)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(image_size)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(0)
    chunks[#chunks + 1] = FALLEN_GRADIENT_U32_LE(0)

    local pad =
        row_pad > 0
        and string.rep("\0", row_pad)
        or ""
    -- BMP rows are stored bottom-up.
    for py = h - 1, 0, -1 do
        local v =
            py / (h - 1)

        local row = {}

        for px = 0, w - 1 do
            local u =
                px / (w - 1)

            -- Diagonal axis:
            -- top-right  => t = 1 => Color 1 (A)
            -- bottom-left => t = 0 => Color 2 (B)
            local t =
                clamp(
                    (u - v + 1) * 0.5,
                    0,
                    1
                )

            local r =
                lerp(
                    b[1],
                    a[1],
                    t
                )

            local g =
                lerp(
                    b[2],
                    a[2],
                    t
                )

            local bb =
                lerp(
                    b[3],
                    a[3],
                    t
                )

            -- BMP pixel order = B, G, R.
            row[#row + 1] =
                string.char(
                    FALLEN_GRADIENT_BYTE(bb),
                    FALLEN_GRADIENT_BYTE(g),
                    FALLEN_GRADIENT_BYTE(r)
                )
        end

        chunks[#chunks + 1] =
            table.concat(row)
            .. pad
    end

    return table.concat(chunks)
end

function FALLEN_GRADIENT_COLOR_KEY(a, b)
    return string.format(
        "%02X%02X%02X-%02X%02X%02X",
        FALLEN_GRADIENT_BYTE(a[1]),
        FALLEN_GRADIENT_BYTE(a[2]),
        FALLEN_GRADIENT_BYTE(a[3]),
        FALLEN_GRADIENT_BYTE(b[1]),
        FALLEN_GRADIENT_BYTE(b[2]),
        FALLEN_GRADIENT_BYTE(b[3])
    )
end

function FALLEN_GRADIENT_IMAGE_READY(handle)
    if not handle then
        return false
    end

    if type(IsImageReady) == "function" then
        local ok, ready =
            pcall(
                IsImageReady,
                handle
            )

        if ok then
            return ready == true
        end
    end

    -- File-backed Drawing images are often immediately usable.
    -- If this build has no readiness API, keep the old texture for one
    -- complete build interval before allowing a swap.
    return true
end

function FALLEN_GRADIENT_IMAGE_FAILED(handle)
    if not handle
        or type(IsImageFailed) ~= "function"
    then
        return false
    end

    local ok, failed =
        pcall(
            IsImageFailed,
            handle
        )

    return ok
        and failed == true
end

function FALLEN_GRADIENT_UNLOAD(handle)
    if not handle then
        return
    end

    if Drawing
        and type(Drawing.UnloadImage) == "function"
    then
        pcall(
            Drawing.UnloadImage,
            handle
        )
    end
end

function FALLEN_GRADIENT_TRY_SWAP(state, wanted_key)
    if not state.pending_handle then
        return false
    end

    if FALLEN_GRADIENT_IMAGE_FAILED(
        state.pending_handle
    ) then
        FALLEN_GRADIENT_UNLOAD(
            state.pending_handle
        )

        state.pending_handle = nil
        state.pending_key = nil
        state.pending_slot = nil

        return false
    end

    if not FALLEN_GRADIENT_IMAGE_READY(
        state.pending_handle
    ) then
        return false
    end

    -- If the user moved the picker again while this image was loading,
    -- discard the stale candidate and keep the current front texture.
    if state.pending_key ~= wanted_key then
        FALLEN_GRADIENT_UNLOAD(
            state.pending_handle
        )

        state.pending_handle = nil
        state.pending_key = nil
        state.pending_slot = nil

        return false
    end

    local old_front =
        state.handle

    state.handle =
        state.pending_handle

    state.key =
        state.pending_key

    state.active_slot =
        state.pending_slot
        or state.active_slot

    state.pending_handle = nil
    state.pending_key = nil
    state.pending_slot = nil

    -- Only now is it safe to release the previous image.
    if old_front
        and old_front ~= state.handle
    then
        FALLEN_GRADIENT_UNLOAD(
            old_front
        )
    end

    return true
end

function FALLEN_GRADIENT_ENSURE_TEXTURE(a, b)
    local state =
        FALLEN_MENU_GRADIENT_TEXTURE

    local key =
        FALLEN_GRADIENT_COLOR_KEY(
            a,
            b
        )

    -- Finish a pending load first. The existing front texture stays visible.
    FALLEN_GRADIENT_TRY_SWAP(
        state,
        key
    )

    if state.key == key
        and state.handle
    then
        return state.handle
    end

    if type(write_file) ~= "function" then
        return state.handle
    end

    local now = tick()

    -- While dragging, cap texture regeneration to ~20 Hz.
    -- The currently displayed image never gets unloaded during this wait.
    if now - (state.last_build or 0) < 0.05 then
        return state.handle
    end

    -- If a previous candidate is still loading, keep drawing the old front.
    if state.pending_handle then
        return state.handle
    end

    local next_slot =
        state.active_slot == 1
        and 2
        or 1

    local next_path =
        next_slot == 1
        and state.path_a
        or state.path_b

    local bmp =
        FALLEN_GRADIENT_BUILD_BMP(
            a,
            b
        )

    local ok_write =
        pcall(
            write_file,
            next_path,
            bmp
        )

    if not ok_write then
        return state.handle
    end

    local candidate = nil

    pcall(function()
        if Drawing
            and type(Drawing.LoadImageFromFile) == "function"
        then
            candidate =
                Drawing.LoadImageFromFile(
                    next_path
                )
        elseif type(LoadImage) == "function" then
            candidate =
                LoadImage(
                    next_path
                )
        end
    end)

    state.last_build = now

    if not candidate then
        return state.handle
    end

    state.pending_handle = candidate
    state.pending_key = key
    state.pending_slot = next_slot

    -- If the backend made it ready synchronously, swap immediately.
    -- Otherwise the old front remains visible until a later frame.
    FALLEN_GRADIENT_TRY_SWAP(
        state,
        key
    )

    return
        state.handle
        or state.pending_handle
end

function FALLEN_GRADIENT_MIGRATE_OLD_DEFAULTS()
    if _G.FALLEN_GRADIENT_DEFAULTS_MIGRATED then
        return
    end

    _G.FALLEN_GRADIENT_DEFAULTS_MIGRATED = true

    -- Existing configs may still contain the old purple/blue defaults.
    -- Migrate only that exact old default pair; custom user colors stay intact.
    local old_a =
        math.abs((tonumber(S.menu_gradient_a_h) or 0) - 0.62) < 0.0001
        and math.abs((tonumber(S.menu_gradient_a_s) or 0) - 0.68) < 0.0001
        and math.abs((tonumber(S.menu_gradient_a_v) or 0) - 0.92) < 0.0001

    local old_b =
        math.abs((tonumber(S.menu_gradient_b_h) or 0) - 0.82) < 0.0001
        and math.abs((tonumber(S.menu_gradient_b_s) or 0) - 0.62) < 0.0001
        and math.abs((tonumber(S.menu_gradient_b_v) or 0) - 0.80) < 0.0001

    if old_a and old_b then
        S.menu_gradient_a_h = 0.00
        S.menu_gradient_a_s = 0.00
        S.menu_gradient_a_v = 0.00

        S.menu_gradient_b_h = 0.625
        S.menu_gradient_b_s = 0.85
        S.menu_gradient_b_v = 0.85
    end
end

function FALLEN_DRAW_MENU_DIAGONAL_GRADIENT(
    x,
    y,
    w,
    h,
    alpha_mul
)
    if w <= 1
        or h <= 1
    then
        return
    end

    FALLEN_GRADIENT_MIGRATE_OLD_DEFAULTS()

    local a =
        FALLEN_MENU_GRADIENT_COLOR(
            "menu_gradient_a"
        )

    local b =
        FALLEN_MENU_GRADIENT_COLOR(
            "menu_gradient_b"
        )

    local shell_alpha =
        0.50
        * clamp(
            alpha_mul or 1,
            0,
            1
        )

    local handle =
        FALLEN_GRADIENT_ENSURE_TEXTURE(
            a,
            b
        )

    if handle
        and type(DrawImage) == "function"
    then
        -- Single rounded image: no diagonal-line endpoints can poke through
        -- the menu sides, and sidebar vector icons remain perfectly clean.
        pcall(
            DrawImage,
            handle,
            x,
            y,
            w,
            h,
            1,
            1,
            1,
            shell_alpha,
            OUTER_R
        )

        return
    end

    -- Safe fallback while the local texture is loading.
    local mid = {
        lerp(b[1], a[1], 0.5),
        lerp(b[2], a[2], 0.5),
        lerp(b[3], a[3], 0.5),
        shell_alpha,
    }

    rounded_fill(
        x,
        y,
        w,
        h,
        OUTER_R,
        mid
    )
end

function FALLEN_APPLY_STYLE_COLOR()
    -- Enforce Default after any external or legacy configuration changes.
    S.menu_type = "default"
    local t = "default"

    local cache_h = tonumber(S.menu_style_h) or 0.6214285714
    local cache_s = tonumber(S.menu_style_s) or 0.70
    local cache_v = tonumber(S.menu_style_v) or 1.00
    local cache_a = tonumber(S.menu_style_alpha) or 100

    if A.menu_style_cache_type == t
        and A.menu_style_cache_h == cache_h
        and A.menu_style_cache_s == cache_s
        and A.menu_style_cache_v == cache_v
        and A.menu_style_cache_a == cache_a
    then
        return
    end

    A.menu_style_cache_type = t
    A.menu_style_cache_h = cache_h
    A.menu_style_cache_s = cache_s
    A.menu_style_cache_v = cache_v
    A.menu_style_cache_a = cache_a

    local accent_r, accent_g, accent_b =
        hsv_to_rgb(
            cache_h,
            cache_s,
            cache_v
        )

    local accent_a =
        clamp(
            cache_a / 100,
            0,
            1
        )

    C.accent = {
        accent_r,
        accent_g,
        accent_b,
        accent_a,
    }

    -- These remain the source's fixed widget surfaces.
    C.frame_inactive = { 0.023, 0.039, 0.070, 1.00 }
    C.frame_active   = { 0.043, 0.070, 0.137, 1.00 }

    C.button         = { 0.031, 0.035, 0.058, 1.00 }
    C.button_hovered = { 0.050, 0.054, 0.078, 1.00 }
    C.button_active  = { 0.070, 0.074, 0.098, 1.00 }

    C.group_box_bg   = { 0.019, 0.035, 0.062, 1.00 }

    C.card           = C.group_box_bg
    C.card_hover     = C.button_hovered
    C.selected       = { 0.043, 0.070, 0.137, 0.80 }

    C.border         = { 1.000, 1.000, 1.000, 0.03 }
    C.divider        = { 1.000, 1.000, 1.000, 0.03 }

    C.text           = { 1.000, 1.000, 1.000, 1.00 }
    C.text_dim       = { 0.510, 0.520, 0.560, 1.00 }
    C.text_faint     = { 1.000, 1.000, 1.000, 0.50 }

    C.toggle_off     = C.frame_inactive
    C.toggle_knob    = C.text_dim

    -- Source accent affects only highlight details, not the dark frame surface.
    C.accent_dim     = C.frame_active
    C.accent_soft    = { 0.043, 0.070, 0.137, 0.65 }

    if t == "gradient"
        or t == "blur"
    then
        -- Preserve the user's optional gradient feature, but all widgets
        -- still keep the supplied Neverlose source styling.
        S.menu_type = "gradient"
        C.outer   = { 0.000, 0.000, 0.000, 0.00 }
        C.sidebar = { 0.000, 0.000, 0.000, 0.00 }
        C.content = { 0.000, 0.000, 0.000, 0.00 }

    elseif t == "glass"
        or t == "ass"
    then
        C.outer   = { 0.008, 0.008, 0.008, 0.72 }
        C.sidebar = { 0.008, 0.008, 0.008, 0.70 }
        C.content = { 0.008, 0.008, 0.008, 0.82 }

    else
        S.menu_type = "default"
        C.outer   = { 0.008, 0.008, 0.008, 1.00 }
        C.sidebar = { 0.008, 0.008, 0.008, 0.90 }
        C.content = { 0.008, 0.008, 0.008, 1.00 }
    end
end

-- =========================================================
-- New cheat API bridge
-- =========================================================
function FALLEN_CHEAT_SET_FEATURE(
    name,
    enabled
)
    if not cheat then
        return false
    end

    enabled =
        enabled == true

    if type(cheat.enable) == "function" then
        local ok, result =
            pcall(
                cheat.enable,
                tostring(name),
                enabled
            )

        if ok
            and result ~= false
        then
            return true
        end
    end

    local applied = false

    pcall(function()
        local module =
            cheat[name]

        if module ~= nil
            and type(module) == "table"
        then
            module.enabled = enabled
            applied = true
        end
    end)

    return applied
end

-- =========================================================
-- Glass material
-- Glass uses the normal translucent Fallen surfaces only.
-- =========================================================


function FALLEN_GLOW_COLOR()
    local r, g, b =
        hsv_to_rgb(
            tonumber(S.menu_glow_h) or 0,
            tonumber(S.menu_glow_s) or 0,
            tonumber(S.menu_glow_v) or 0
        )

    return {
        r,
        g,
        b,
        clamp(
            (tonumber(S.menu_glow_alpha) or 100) / 100,
            0,
            1
        ),
    }
end

function FALLEN_DRAW_ROUNDED_GLOW_FRAME(
    x,
    y,
    w,
    h,
    radius,
    color,
    thickness
)
    -- Do not construct the glow from lines/arcs.
    -- A line-based perimeter can rasterize different joins on different
    -- sides and leave single-pixel holes.
    --
    -- Instead every glow level is one COMPLETE rounded surface.
    -- The caller expands every level equally:
    --   x - i, y - i, w + i*2, h + i*2, radius + i
    -- so spacing is exactly symmetric on left/right/top/bottom and corners.
    --
    -- The actual menu/panel is drawn afterwards, covering the interior.
    -- Therefore only the outside part of these complete surfaces is visible.
    rounded_fill(
        x,
        y,
        w,
        h,
        radius,
        color
    )
end


function FALLEN_DRAW_FOV_STYLE_ROUNDED_GLOW(
    x,
    y,
    w,
    h,
    radius,
    color,
    strength,
    spread
)
    color =
        color
        or { 0, 0, 0, 1 }

    strength =
        clamp(
            tonumber(strength) or 1,
            0,
            2
        )

    spread =
        clamp(
            tonumber(spread) or 6,
            1,
            12
        )

    if strength <= 0.001
        or (color[4] or 0) <= 0.001
    then
        return
    end

    -- Exact Aimbot FOV glow sampling.
    local total_spread =
        spread * 3.0

    local layers =
        8

    -- Full rounded surfaces overlap. Convert the FOV target opacity at each
    -- distance into the incremental alpha needed for this surface so the
    -- FINAL visible falloff equals the FOV curve instead of over-darkening.
    --
    -- target_i = 0.20 * colorAlpha * strength * (1 - t)^2
    -- target_i = 1 - (1 - layerAlpha_i) * (1 - target_{i+1})
    local next_target =
        0

    for layer = layers - 1, 0, -1 do
        local t =
            layer / (layers - 1)

        local falloff =
            1 - t

        local offset =
            t * total_spread

        local target_alpha =
            clamp(
                (color[4] or 1)
                * strength
                * falloff
                * falloff
                * 0.20,
                0,
                0.95
            )

        local layer_alpha =
            0

        if target_alpha > next_target then
            layer_alpha =
                1
                - (
                    (1 - target_alpha)
                    / math.max(
                        0.0001,
                        1 - next_target
                    )
                )
        end

        layer_alpha =
            clamp(
                layer_alpha,
                0,
                0.95
            )

        if layer_alpha > 0.0001 then
            rounded_fill(
                x - offset,
                y - offset,
                w + offset * 2,
                h + offset * 2,
                radius + offset,
                {
                    color[1],
                    color[2],
                    color[3],
                    layer_alpha
                }
            )
        end

        next_target =
            target_alpha
    end
end


function FALLEN_GEAR_HOVER_STEP(hot)
    local now = tick()

    if A.gear_hover_last_t == nil then
        A.gear_hover_last_t = now
    end

    local dt =
        clamp(
            now - A.gear_hover_last_t,
            0,
            0.05
        )

    A.gear_hover_last_t = now

    local p =
        clamp(
            tonumber(A.gear_hover_anim) or 0,
            0,
            1
        )

    if hot then
        -- Full white / full scale after roughly one second.
        p =
            math.min(
                1,
                p + dt / 1.0
            )
    else
        -- Return a little faster so the control stays responsive.
        p =
            math.max(
                0,
                p - dt / 0.35
            )
    end

    A.gear_hover_anim = p
    return smooth01(p)
end

function FALLEN_DRAW_GEAR(cx, cy, hot, hover_anim)
    local p =
        clamp(
            tonumber(hover_anim) or 0,
            0,
            1
        )

    local scale =
        1
        + 0.14 * p

    local base =
        C.text_dim

    local col = {
        lerp(base[1] or 0.5, 1.0, p),
        lerp(base[2] or 0.5, 1.0, p),
        lerp(base[3] or 0.5, 1.0, p),
        1.0,
    }

    local hole_base =
        C.sidebar

    local hole_col = {
        lerp(hole_base[1] or 0.08, 0.10, p),
        lerp(hole_base[2] or 0.08, 0.105, p),
        lerp(hole_base[3] or 0.09, 0.125, p),
        1.0,
    }

    -- Outer gear body.
    circle_fill(
        cx,
        cy,
        4.9 * scale,
        col
    )

    -- Eight smooth teeth around the body.
    for i = 0, 7 do
        local a =
            (i / 8)
            * math.pi
            * 2

        circle_fill(
            cx
                + math.cos(a)
                * 6.1
                * scale,
            cy
                + math.sin(a)
                * 6.1
                * scale,
            2.15 * scale,
            col
        )
    end

    -- Clean center hole.
    circle_fill(
        cx,
        cy,
        2.35 * scale,
        hole_col
    )

    circle(
        cx,
        cy,
        2.85 * scale,
        alpha(col, 0.22),
        1
    )
end

function FALLEN_MENU_SETTINGS_STEP()
    local now = tick()

    if A.menu_settings_last_t == nil then
        A.menu_settings_last_t = now
    end

    local dt =
        clamp(
            now - A.menu_settings_last_t,
            0,
            0.05
        )

    A.menu_settings_last_t = now

    local target =
        A.menu_settings_open
        and 1
        or 0

    local speed = 14

    A.menu_settings_anim =
        exp_chase(
            A.menu_settings_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.menu_settings_anim or 0) < 0.018
    then
        A.menu_settings_anim = 0
    elseif target == 1
        and (A.menu_settings_anim or 0) > 0.992
    then
        A.menu_settings_anim = 1
    end

    return
        clamp(
            A.menu_settings_anim or 0,
            0,
            1
        )
end


function FALLEN_MENU_SCALE_DROPDOWN_STEP()
    local now = tick()

    if A.menu_scale_dropdown_last_t == nil then
        A.menu_scale_dropdown_last_t = now
    end

    local dt =
        clamp(
            now - A.menu_scale_dropdown_last_t,
            0,
            0.05
        )

    A.menu_scale_dropdown_last_t = now

    local target =
        A.menu_scale_dropdown_open
        and 1
        or 0

    local speed =
        target > (A.menu_scale_dropdown_anim or 0)
        and 14
        or 10

    A.menu_scale_dropdown_anim =
        exp_chase(
            A.menu_scale_dropdown_anim or 0,
            target,
            speed,
            dt
        )

    if target == 0
        and (A.menu_scale_dropdown_anim or 0) < 0.015
    then
        A.menu_scale_dropdown_anim = 0
    elseif target == 1
        and (A.menu_scale_dropdown_anim or 0) > 0.992
    then
        A.menu_scale_dropdown_anim = 1
    end

    return
        clamp(
            A.menu_scale_dropdown_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_MENU_SCALE_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local raw =
        FALLEN_MENU_SCALE_DROPDOWN_STEP()

    if raw <= 0.002
        and not A.menu_scale_dropdown_open
    then
        return false
    end

    local options = {
        "Auto",
        100,
        125,
        150,
        175,
        200,
    }

    local item_h = 27
    local full_h =
        #options
        * item_h

    local visible_h =
        full_h
        * ease_out_cubic(raw)

    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(x, y, w, panel_h, 7, 0.95)

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, value in ipairs(options) do
        local iy =
            y
            + (i - 1)
            * item_h

        local reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                (
                    value == "Auto"
                    and tostring(S.menu_scale_percent) == "Auto"
                )
                or (
                    type(value) == "number"
                    and tonumber(S.menu_scale_percent) == value
                )

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 3,
                    3,
                    item_h - 6,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                value == "Auto"
                    and "Auto"
                    or (tostring(value) .. "%"),
                FALLEN_HOVER_TEXT(
                    "menu_scale_option:" .. tostring(value),
                    item_hot,
                    selected and C.text or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.menu_scale_dropdown_open
            then
                S.menu_scale_percent = value
                A.menu_scale_dropdown_open = false
                return true
            end
        end
    end

    return panel_hot
end

function FALLEN_DRAW_MENU_GRADIENT_COLOR_ROW(
    mx,
    my,
    clicked,
    x,
    y,
    w,
    label,
    prefix
)
    local hot =
        row_hover(
            mx,
            my,
            x,
            y,
            w,
            41
        )

    text(
        x + 13,
        y + 14,
        label,
        FALLEN_HOVER_TEXT(
            prefix .. "_row",
            hot,
            C.text
        )
    )

    local swatch_s = 20

    local swatch_x =
        x + w
        - swatch_s
        - 12

    local swatch_y =
        y + 10

    local c =
        world_color_from_prefix(
            prefix
        )

    world_square_swatch(
        swatch_x,
        swatch_y,
        swatch_s,
        c
    )

    local swatch_hot =
        hover(
            mx,
            my,
            swatch_x,
            swatch_y,
            swatch_s,
            swatch_s
        )

    if clicked
        and swatch_hot
    then
        FALLEN_COLOR_INPUT_STOP(true)

        if A.world_color_picker_open
            and A.world_color_picker_key == prefix
        then
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
        else
            A.world_color_picker_key = prefix
            A.world_color_picker_open = true
            A.world_color_picker_drag = nil
            A.fov_picker_open = false
            A.fov_picker_drag = nil
        end

        A.world_color_picker_anchor_x =
            FALLEN_UI_X(
                swatch_x
            )

        A.world_color_picker_anchor_y =
            FALLEN_UI_Y(
                swatch_y
            )

        A.world_color_picker_anchor_w =
            FALLEN_UI_LEN(
                swatch_s
            )

        A.world_color_picker_anchor_h =
            FALLEN_UI_LEN(
                swatch_s
            )

        if numeric_stop then
            numeric_stop(true)
        end
    end

    return hot
end


function FALLEN_DRAW_MENU_SETTINGS(mx, my, clicked, lmb, anchor_x, anchor_y)
    local raw = FALLEN_MENU_SETTINGS_STEP()

    if raw <= 0.001 and not A.menu_settings_open then
        A.menu_scale_dropdown_open = false
        A.menu_scale_dropdown_anim = 0
        return false
    end

    local parent_alpha = MENU_RENDER_ALPHA
    MENU_RENDER_ALPHA = parent_alpha * ease_out_cubic(raw)

    local anim =
        A.menu_settings_open
        and ease_out_cubic(raw)
        or ease_in_out_cubic(raw)

    local pw = 278
    local nested_glow = fallen_nested_amount(
        "menu:glow", S.menu_glow_enabled == true)
    -- Grow the popup only for the Glow Strength child row.
    local ph = 385 + 41 * nested_glow
        + (A.secret_unlocked and 41 or 0)

    local px = snap(anchor_x + 18)
    -- Fixed top coordinate: expanding dependent settings never moves the popup.
    local py = snap(anchor_y - (426 + (A.secret_unlocked and 41 or 0)) - 18)
    local shell_h = ph

    local interactive = raw > 0.96 and A.menu_settings_open

    -- When Glow Color picker is open, clicks belong to the picker first.
    -- Do not close the whole Menu settings popup while choosing colors.
    if A.world_color_picker_open
        and (
            A.world_color_picker_key == "menu_glow"
            or A.world_color_picker_key == "menu_style"
        )
    then
        interactive = true
    end

    local ui_clicked = clicked and interactive
    local row_clicked =
        ui_clicked
        and not A.menu_scale_dropdown_open

    FALLEN_POPUP_GLOW(px, py, pw, shell_h, 12, 1)

    rounded_fill(
        px, py, pw, shell_h, 12,
        C.group_box_bg
    )

    text(px + 14, py + 12, "Menu settings", C.text)

    if shell_h > 36 then
        line(px + 12, py + 35, px + pw - 12, py + 35, C.divider, 1)
    end

    local box_x = px + pw - 111
    local box_y = py + 48
    local box_w = 92
    local box_h = 25

    if shell_h > 77 then
        local menu_scale_hot =
            row_hover(mx, my, px + 8, py + 40, pw - 16, 41)

        text(
            px + 21,
            py + 54,
            "Menu Scale",
            FALLEN_HOVER_TEXT("menu_scale_row", menu_scale_hot, C.text)
        )

        local hot = hover(mx, my, box_x, box_y, box_w, box_h)

        rounded_fill(
            box_x, box_y, box_w, box_h, 6,
            hot
                and C.button_hovered
                or C.frame_inactive
        )

        local shown =
            tostring(S.menu_scale_percent) == "Auto"
            and "Auto"
            or (
                tostring(math.floor(tonumber(S.menu_scale_percent) or 100))
                .. "%"
            )

        text(box_x + 10, box_y + 7, shown, C.text)
        text(
            box_x + box_w - 16,
            box_y + 7,
            A.menu_scale_dropdown_open and "^" or "v",
            C.text_dim
        )

        if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
                ui_clicked,
                "menu_scale_dropdown_open"
            )
            and hot
        then
            A.menu_scale_dropdown_open = not A.menu_scale_dropdown_open
        end
    end

    if shell_h > 83 then
        line(px + 12, py + 80, px + pw - 12, py + 80, C.divider, 1)

        -- Main Menu Glow is a real on/off option; color lives on the same row.
        local row_x, row_w = px + 8, pw - 16
        local glow_y = py + 81
        local swatch_x = row_x + row_w - 30
        local swatch_y = glow_y + 11
        local swatch_s = 18
        local swatch_hot = hover(mx, my,
            swatch_x, swatch_y, swatch_s, swatch_s)
        toggle_row(mx, my, row_clicked and not swatch_hot,
            row_x, glow_y, row_w, "Glow", "menu_glow_enabled", false)

        local gr, gg, gb = hsv_to_rgb(
            tonumber(S.menu_glow_h) or 0,
            tonumber(S.menu_glow_s) or 0,
            tonumber(S.menu_glow_v) or 1)
        world_square_swatch(swatch_x, swatch_y, swatch_s,
            {gr, gg, gb, (tonumber(S.menu_glow_alpha) or 100) / 100})
        if ui_clicked and swatch_hot then
            FALLEN_COLOR_INPUT_STOP(true)
            if A.world_color_picker_open
                and A.world_color_picker_key == "menu_glow" then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            else
                A.world_color_picker_key = "menu_glow"
                A.world_color_picker_open = true
                A.world_color_picker_drag = nil
                A.fov_picker_open = false
                A.fov_picker_drag = nil
            end
            A.world_color_picker_anchor_x = FALLEN_UI_X(swatch_x)
            A.world_color_picker_anchor_y = FALLEN_UI_Y(swatch_y)
            A.world_color_picker_anchor_w = FALLEN_UI_LEN(swatch_s)
            A.world_color_picker_anchor_h = FALLEN_UI_LEN(swatch_s)
            if numeric_stop then numeric_stop(true) end
        end

        local child_row_h = 41 * nested_glow
        local old_alpha = MENU_RENDER_ALPHA
        if nested_glow > 0.015 then
            MENU_RENDER_ALPHA = old_alpha * fallen_nested_alpha(nested_glow)
            local can_edit = row_clicked and nested_glow > 0.96
            line(px + 12, py + 121, px + pw - 12, py + 121, C.divider, 1)
            slider_row(mx, my, can_edit, lmb and nested_glow > 0.96,
                row_x + 13, py + 122, row_w - 13,
                "Strength", "menu_glow_strength", 0, 200, "int")
            MENU_RENDER_ALPHA = old_alpha
        end
        if not S.menu_glow_enabled
            and A.active_slider == "menu_glow_strength" then
            A.active_slider = nil
        end

        local weather_y = py + 122 + child_row_h
        local function separator(y)
            line(px + 12, y, px + pw - 12, y, C.divider, 1)
        end
        local function menu_opt(y, label, key)
            separator(y - 1)
            toggle_row(mx, my, row_clicked, row_x, y, row_w,
                label, key, false)
        end

        menu_opt(weather_y, "Snow", "menu_snow")
        menu_opt(weather_y + 41, "Rain", "menu_rain")
        menu_opt(weather_y + 82, "Lightning", "menu_lightning")
        menu_opt(weather_y + 123, "Dark Background", "menu_dark_background")
        menu_opt(weather_y + 164, "Hotkeys", "keybinds_list_enabled")
        separator(weather_y + 204)
        FALLEN_DRAW_MENU_GRADIENT_COLOR_ROW(
            mx, my, row_clicked, row_x,
            weather_y + 205, row_w,
            "Menu Style Color", "menu_style")
        if A.secret_unlocked then
            menu_opt(weather_y + 246, "???", "secret_enabled")
        end

        local scale_dropdown_hot =
            FALLEN_DRAW_MENU_SCALE_DROPDOWN(
                mx, my, ui_clicked,
                box_x, box_y + box_h + 4, box_w
            )

        local popup_hot = hover(mx, my, px, py, pw, shell_h)
        local anchor_hot = hover(mx, my, anchor_x - 11, anchor_y - 11, 22, 22)

        if interactive
            and clicked
            and not popup_hot
            and not anchor_hot
            and not scale_dropdown_hot
        then
            A.menu_settings_open = false
            A.world_rain_settings_open = false
            A.world_thunder_settings_open = false
            A.menu_scale_dropdown_open = false
        end

        MENU_RENDER_ALPHA = parent_alpha
        return popup_hot or scale_dropdown_hot
    end

    local scale_dropdown_hot =
        FALLEN_DRAW_MENU_SCALE_DROPDOWN(
            mx, my, ui_clicked,
            box_x, box_y + box_h + 4, box_w
        )

    local popup_hot = hover(mx, my, px, py, pw, shell_h)
    local anchor_hot = hover(mx, my, anchor_x - 11, anchor_y - 11, 22, 22)

    if interactive
        and clicked
        and not popup_hot
        and not anchor_hot
        and not scale_dropdown_hot
    then
        A.menu_settings_open = false
        A.menu_scale_dropdown_open = false
    end

    MENU_RENDER_ALPHA = parent_alpha
    return
        popup_hot
        or scale_dropdown_hot
end


-- =========================================================
-- Simple Hotkeys overlay
-- =========================================================

function FALLEN_KEYBINDS_STEP()
    local now =
        tick()

    if A.keybinds_panel_last_t == nil then
        A.keybinds_panel_last_t =
            now
    end

    local dt =
        clamp(
            now - A.keybinds_panel_last_t,
            0,
            0.05
        )

    A.keybinds_panel_last_t =
        now

    local target =
        S.keybinds_list_enabled == true
        and 1
        or 0

    A.keybinds_panel_anim =
        exp_chase(
            A.keybinds_panel_anim or 0,
            target,
            target > (A.keybinds_panel_anim or 0)
                and 12
                or 9,
            dt
        )

    if target == 0
        and (A.keybinds_panel_anim or 0) < 0.015
    then
        A.keybinds_panel_anim =
            0
    elseif target == 1
        and (A.keybinds_panel_anim or 0) > 0.992
    then
        A.keybinds_panel_anim =
            1
    end

    return
        clamp(
            A.keybinds_panel_anim or 0,
            0,
            1
        )
end


function FALLEN_HOTKEYS_ROUNDED_FILL(
    x,
    y,
    w,
    h,
    radius,
    color
)
    -- Pixel-lock the whole shape first.
    x =
        math.floor(
            tonumber(x) or 0
            + 0.5
        )

    y =
        math.floor(
            tonumber(y) or 0
            + 0.5
        )

    w =
        math.max(
            1,
            math.floor(
                tonumber(w) or 1
                + 0.5
            )
        )

    h =
        math.max(
            1,
            math.floor(
                tonumber(h) or 1
                + 0.5
            )
        )

    radius =
        math.floor(
            clamp(
                tonumber(radius) or 0,
                0,
                math.min(w, h) * 0.5
            )
            + 0.5
        )

    if radius <= 0 then
        fill(
            x,
            y,
            w,
            h,
            color
        )

        return
    end

    local x2 =
        x + w

    local y2 =
        y + h

    local rr =
        radius * radius

    -- Top and bottom corner rows are each ONE continuous horizontal strip.
    -- That guarantees perfect left/right symmetry at this small 120x35 size.
    for yy = 0, radius - 1 do
        local dy =
            radius
            - yy
            - 0.5

        local dx =
            math.floor(
                math.sqrt(
                    math.max(
                        0,
                        rr - dy * dy
                    )
                )
                + 0.5
            )

        local left =
            x
            + radius
            - dx

        local right =
            x2
            - radius
            + dx

        local strip_w =
            math.max(
                0,
                right - left
            )

        if strip_w > 0 then
            fill(
                left,
                y + yy,
                strip_w,
                1,
                color
            )

            fill(
                left,
                y2 - yy - 1,
                strip_w,
                1,
                color
            )
        end
    end

    local middle_h =
        h
        - radius * 2

    if middle_h > 0 then
        fill(
            x,
            y + radius,
            w,
            middle_h,
            color
        )
    end
end


function FALLEN_DRAW_HOTKEYS_FOV_GLOW(
    x,
    y,
    w,
    h,
    radius
)
    -- Final tuned values:
    -- Strength 158, Spread 5, Alpha 100.
    local strength =
        1.58

    local spread =
        5

    local total_spread =
        spread * 3.0

    local layers =
        8

    local next_target =
        0

    for layer = layers - 1, 0, -1 do
        local t =
            layer / (layers - 1)

        local falloff =
            1 - t

        local offset =
            t * total_spread

        local target_alpha =
            clamp(
                1.0
                * strength
                * falloff
                * falloff
                * 0.20,
                0,
                0.95
            )

        local layer_alpha =
            0

        if target_alpha > next_target then
            layer_alpha =
                1
                - (
                    (1 - target_alpha)
                    / math.max(
                        0.0001,
                        1 - next_target
                    )
                )
        end

        layer_alpha =
            clamp(
                layer_alpha,
                0,
                0.95
            )

        if layer_alpha > 0.0001 then
            FALLEN_HOTKEYS_ROUNDED_FILL(
                x - offset,
                y - offset,
                w + offset * 2,
                h + offset * 2,
                radius + offset,
                {
                    0,
                    0,
                    0,
                    layer_alpha
                }
            )
        end

        next_target =
            target_alpha
    end
end


function FALLEN_HOTKEYS_ITEM_ROWS()
    local rows = {}

    if S.silent_enabled == true and S.silent_bind_visible ~= false then
        local silent_vk =
            math.floor(
                tonumber(S.silent_key)
                or 0
            )

        rows[#rows + 1] = {
            id = "silent",
            label = "Silent",
            icon = "silent",
            active =
                silent_vk <= 0
                or FALLEN_BIND_ACTIVE("silent") == true,
        }
    end

    return rows
end


function FALLEN_HOTKEYS_ITEM_STEP(
    id,
    target
)
    id =
        tostring(
            id or "item"
        )

    local now =
        tick()

    if type(A.keybinds_item_last_t) ~= "table" then
        A.keybinds_item_last_t =
            {}
    end

    local last =
        tonumber(
            A.keybinds_item_last_t[id]
        )

    if not last then
        last =
            now
    end

    local dt =
        clamp(
            now - last,
            0,
            0.05
        )

    -- IMPORTANT: one timestamp per hotkey row.
    -- Aimbot can no longer consume Silent's dt in the same render frame.
    A.keybinds_item_last_t[id] =
        now

    local current =
        tonumber(
            A.keybinds_item_anim[id]
        )
        or 0

    current =
        exp_chase(
            current,
            target and 1 or 0,
            target and 17 or 12,
            dt
        )

    A.keybinds_item_anim[id] =
        current

    return
        clamp(
            current,
            0,
            1
        )
end


function FALLEN_DRAW_HOTKEYS_SWITCH(
    x,
    y,
    w,
    h,
    t,
    rounding
)
    t =
        clamp(
            tonumber(t) or 0,
            0,
            1
        )

    local track =
        mix_color(
            { 0.080, 0.084, 0.095, 0.95 },
            { 0.180, 0.185, 0.205, 0.98 },
            t
        )

    local knob =
        mix_color(
            { 0.52, 0.54, 0.60, 1.00 },
            { 0.96, 0.96, 0.99, 1.00 },
            t
        )

    local track_rounding =
        clamp(
            tonumber(rounding)
            or 8,
            0,
            h * 0.5
        )

    FALLEN_HOTKEYS_ROUNDED_FILL(
        x, y, w, h, track_rounding,
        { 0.16, 0.19, 0.27, 0.94 }
    )
    FALLEN_HOTKEYS_ROUNDED_FILL(
        x + 1, y + 1, w - 2, h - 2,
        math.max(0, track_rounding - 1), track
    )

    local pad =
        1.5

    local knob_d =
        h - pad * 2

    local knob_x =
        lerp(
            x + pad,
            x + w - pad - knob_d,
            t
        )

    circle_fill(
        knob_x + knob_d * 0.5,
        y + h * 0.5,
        knob_d * 0.5,
        knob
    )
end


function FALLEN_DRAW_HOTKEYS_ITEM(
    x,
    y,
    row
)
    local t =
        FALLEN_HOTKEYS_ITEM_STEP(
            tostring(
                row.id or "item"
            ),
            row.active == true
        )

    local switch_pill_w =
        34

    local item_h =
        23

    local gap =
        6

    local label_pill_w =
        72

    local child_rounding =
        clamp(
            8,
            0,
            item_h * 0.5
        )

    local child_fill =
        {
            0.008,
            0.008,
            0.010,
            0.62
        }

    local child_glow_color =
        { 0, 0, 0, 1 }

    -- Same style as Hotkeys header, glow only a little weaker.
    FALLEN_DRAW_FOV_STYLE_ROUNDED_GLOW(
        x,
        y,
        switch_pill_w,
        item_h,
        child_rounding,
        child_glow_color,
        1.05,
        3.9
    )

    FALLEN_HOTKEYS_ROUNDED_FILL(
        x,
        y,
        switch_pill_w,
        item_h,
        child_rounding,
        child_fill
    )

    FALLEN_DRAW_HOTKEYS_SWITCH(
        x + 7,
        y + 6.5,
        20,
        10,
        t,
        child_rounding
    )

    local label_x =
        x
        + switch_pill_w
        + gap

    FALLEN_DRAW_FOV_STYLE_ROUNDED_GLOW(
        label_x,
        y,
        label_pill_w,
        item_h,
        child_rounding,
        child_glow_color,
        1.05,
        3.9
    )

    FALLEN_HOTKEYS_ROUNDED_FILL(
        label_x,
        y,
        label_pill_w,
        item_h,
        child_rounding,
        child_fill
    )

    local item_icon =
        nil

    if row.icon == "aimbot" then
        item_icon =
            FALLEN_AIMBOT_TAB_ICON_GET()
    elseif row.icon == "silent" then
        item_icon =
            FALLEN_SILENT_TAB_ICON_GET()
    end

    local text_x =
        label_x + 10

    if item_icon
        and type(DrawImage) == "function"
    then
        local icon_size =
            12

        pcall(
            DrawImage,
            item_icon,
            FALLEN_UI_X(
                label_x + 8
            ),
            FALLEN_UI_Y(
                y + 5.5
            ),
            math.floor(
                FALLEN_UI_LEN(icon_size)
                + 0.5
            ),
            math.floor(
                FALLEN_UI_LEN(icon_size)
                + 0.5
            ),
            1,
            1,
            1,
            MENU_RENDER_ALPHA,
            0
        )

        text_x =
            label_x + 25
    end

    text(
        text_x,
        y + 6,
        tostring(
            row.label or "Bind"
        ),
        mix_color(
            {
                0.72,
                0.73,
                0.77,
                1
            },
            {
                0.96,
                0.96,
                0.99,
                1
            },
            t * 0.55
        )
    )

    return
        switch_pill_w
        + gap
        + label_pill_w,
        item_h
end


function FALLEN_DRAW_KEYBINDS_LIST()
    local panel_anim =
        FALLEN_KEYBINDS_STEP()

    if panel_anim <= 0.002
        and S.keybinds_list_enabled ~= true
    then
        return
    end

    local rows =
        FALLEN_HOTKEYS_ITEM_ROWS()

    local row_count =
        #rows

    local sw, sh =
        screen_size()

    -- Header NEVER gets taller when binds appear.
    local panel_w =
        120

    local panel_h =
        35

    local panel_rounding =
        clamp(
            8,
            0,
            panel_h * 0.5
        )

    local child_h =
        23

    local child_gap =
        6

    local child_start_gap =
        8

    -- Only used to keep the detached pills on screen while dragging.
    local total_visual_h =
        panel_h
        + (
            row_count > 0
            and (
                child_start_gap
                + row_count * child_h
                + math.max(
                    0,
                    row_count - 1
                ) * child_gap
            )
            or 0
        )

    local base_x =
        math.floor(
            sw
            * clamp(
                tonumber(S.hotkeys_pos_x) or 0.008,
                0,
                1
            )
            + 0.5
        )

    local base_y =
        math.floor(
            sh
            * clamp(
                tonumber(S.hotkeys_pos_y) or 0.042,
                0,
                1
            )
            + 0.5
        )

    base_x =
        clamp(
            base_x,
            0,
            math.max(
                0,
                sw - panel_w
            )
        )

    base_y =
        clamp(
            base_y,
            0,
            math.max(
                0,
                sh - total_visual_h
            )
        )

    local open_ease =
        ease_out_cubic(
            panel_anim
        )

    local x =
        base_x
        - (1 - open_ease) * 8

    local y =
        base_y

    local mx, my =
        mouse_pos()

    local lmb =
        key_down(
            VK_LBUTTON
        )

    local pressed =
        lmb
        and A.keybinds_panel_prev_lmb ~= true

    -- Drag ONLY by the Hotkeys header, not by the detached bind pills.
    if pressed
        and hover(
            mx,
            my,
            x,
            y,
            panel_w,
            panel_h
        )
    then
        A.keybinds_panel_dragging =
            true

        A.keybinds_panel_drag_off_x =
            mx - base_x

        A.keybinds_panel_drag_off_y =
            my - base_y

        A.active_slider =
            nil
    end

    if A.keybinds_panel_dragging
        and lmb
    then
        base_x =
            clamp(
                mx
                - (
                    tonumber(
                        A.keybinds_panel_drag_off_x
                    )
                    or 0
                ),
                0,
                math.max(
                    0,
                    sw - panel_w
                )
            )

        base_y =
            clamp(
                my
                - (
                    tonumber(
                        A.keybinds_panel_drag_off_y
                    )
                    or 0
                ),
                0,
                math.max(
                    0,
                    sh - total_visual_h
                )
            )

        S.hotkeys_pos_x =
            sw > 0
            and base_x / sw
            or 0

        S.hotkeys_pos_y =
            sh > 0
            and base_y / sh
            or 0

        x =
            base_x

        y =
            base_y
    elseif not lmb then
        A.keybinds_panel_dragging =
            false
    end

    A.keybinds_panel_prev_lmb =
        lmb == true

    local old_alpha =
        MENU_RENDER_ALPHA

    local old_transform =
        MENU_UI_TRANSFORM_ACTIVE

    MENU_RENDER_ALPHA =
        open_ease

    MENU_UI_TRANSFORM_ACTIVE =
        false

    -- Only the 120x35 header gets the main Hotkeys glow/background.
    FALLEN_DRAW_HOTKEYS_FOV_GLOW(
        x,
        y,
        panel_w,
        panel_h,
        panel_rounding
    )

    FALLEN_HOTKEYS_ROUNDED_FILL(
        x,
        y,
        panel_w,
        panel_h,
        panel_rounding,
        {
            0.008,
            0.008,
            0.010,
            0.62
        }
    )

    local header_icon =
        FALLEN_HOTKEYS_ICON_GET()

    if header_icon
        and type(DrawImage) == "function"
    then
        -- Bigger than before: 17px instead of 12px.
        local icon_size =
            17

        pcall(
            DrawImage,
            header_icon,
            FALLEN_UI_X(
                x + 8
            ),
            FALLEN_UI_Y(
                y + 9
            ),
            math.floor(
                FALLEN_UI_LEN(
                    icon_size
                )
                + 0.5
            ),
            math.floor(
                FALLEN_UI_LEN(
                    icon_size
                )
                + 0.5
            ),
            1,
            1,
            1,
            MENU_RENDER_ALPHA,
            0
        )

        text(
            x + 31,
            y + 9,
            "Hotkeys",
            {
                0.92,
                0.92,
                0.95,
                1
            }
        )
    else
        text(
            x + 13,
            y + 9,
            "Hotkeys",
            {
                0.92,
                0.92,
                0.95,
                1
            }
        )
    end

    -- Detached pills underneath. There is NO big parent background behind them.
    if row_count > 0 then
        local child_y =
            y
            + panel_h
            + child_start_gap

        for _, row in ipairs(rows) do
            FALLEN_DRAW_HOTKEYS_ITEM(
                x,
                child_y,
                row
            )

            child_y =
                child_y
                + child_h
                + child_gap
        end
    end

    MENU_RENDER_ALPHA =
        old_alpha

    MENU_UI_TRANSFORM_ACTIVE =
        old_transform
end


-- =========================================================
-- Animated menu-background weather
-- =========================================================

function FALLEN_WEATHER_RAND(a, b)
    a = tonumber(a) or 0
    b = tonumber(b) or 1

    if b < a then
        a, b = b, a
    end

    return
        a
        + (b - a)
        * math.random()
end

function FALLEN_WEATHER_SPAWN_SNOW(screen_w)
    local p = {
        x = FALLEN_WEATHER_RAND(10, math.max(11, screen_w - 10)),
        y = FALLEN_WEATHER_RAND(-18, -4),
        vx = FALLEN_WEATHER_RAND(-8, 8),
        vy = FALLEN_WEATHER_RAND(22, 46),
        r = FALLEN_WEATHER_RAND(0.75, 1.75),
        phase = FALLEN_WEATHER_RAND(0, math.pi * 2),
        a = FALLEN_WEATHER_RAND(0.28, 0.62),
    }

    A.weather_snow[#A.weather_snow + 1] = p
end

function FALLEN_WEATHER_SPAWN_RAIN(screen_w)
    local p = {
        x = FALLEN_WEATHER_RAND(12, math.max(13, screen_w - 12)),
        y = FALLEN_WEATHER_RAND(-36, -8),
        speed = FALLEN_WEATHER_RAND(300, 470),
        drift = FALLEN_WEATHER_RAND(-52, -28),
        len = FALLEN_WEATHER_RAND(10, 20),
        a = FALLEN_WEATHER_RAND(0.20, 0.42),
    }

    A.weather_rain[#A.weather_rain + 1] = p
end

function FALLEN_WEATHER_SPLASH(x, y, normal_x, normal_y)
    local amount =
        math.random(3, 5)

    normal_x = tonumber(normal_x) or 0
    normal_y = tonumber(normal_y) or -1

    for i = 1, amount do
        if #A.weather_splashes >= 48 then
            break
        end

        local life =
            FALLEN_WEATHER_RAND(0.16, 0.34)

        local side =
            FALLEN_WEATHER_RAND(-1, 1)

        local speed =
            FALLEN_WEATHER_RAND(34, 78)

        A.weather_splashes[#A.weather_splashes + 1] = {
            x = x + FALLEN_WEATHER_RAND(-2.2, 2.2),
            y = y + FALLEN_WEATHER_RAND(-1.2, 1.2),

            vx =
                normal_x * speed
                + side * FALLEN_WEATHER_RAND(18, 44),

            vy =
                normal_y * speed
                - FALLEN_WEATHER_RAND(4, 20),

            life = life,
            max_life = life,
            a = FALLEN_WEATHER_RAND(0.32, 0.62),
        }
    end
end

function FALLEN_WEATHER_ADD_SNOW_BANK(
    hit_x,
    menu_y,
    radius,
    incoming_vx,
    incoming_vy
)
    if type(A.weather_snow_bank) ~= "table" then
        A.weather_snow_bank = {}
    end

    if #A.weather_snow_bank >= 32 then
        table.remove(
            A.weather_snow_bank,
            1
        )
    end

    radius =
        clamp(
            tonumber(radius) or 1.2,
            0.85,
            2.25
        )

    A.weather_snow_bank[#A.weather_snow_bank + 1] = {
        -- ABSOLUTE SCREEN coordinates.
        x = tonumber(hit_x) or 0,
        y =
            (tonumber(menu_y) or 0)
            - radius
            - FALLEN_WEATHER_RAND(0.15, 0.9),

        vx =
            (tonumber(incoming_vx) or 0) * 0.22
            + FALLEN_WEATHER_RAND(-5, 5),

        vy =
            math.min(
                0,
                (tonumber(incoming_vy) or 0) * 0.08
            )
            - FALLEN_WEATHER_RAND(0, 5),

        r = radius,
        a = FALLEN_WEATHER_RAND(0.62, 0.94),
        shade = FALLEN_WEATHER_RAND(0.92, 1.0),
    }
end

function FALLEN_WEATHER_UPDATE_SNOW_BANK(
    dt,
    menu_x,
    menu_y,
    menu_w,
    menu_h,
    screen_w,
    screen_h
)
    if type(A.weather_snow_bank) ~= "table" then
        A.weather_snow_bank = {}
    end

    local bank =
        A.weather_snow_bank

    -- ---------------------------------
    -- MENU VELOCITY
    -- ---------------------------------
    local last_menu_x =
        tonumber(A.weather_menu_last_x)
        or menu_x

    local last_menu_y =
        tonumber(A.weather_menu_last_y)
        or menu_y

    local safe_dt =
        math.max(
            0.001,
            dt
        )

    local menu_vx =
        clamp(
            (menu_x - last_menu_x) / safe_dt,
            -1400,
            1400
        )

    local menu_vy =
        clamp(
            (menu_y - last_menu_y) / safe_dt,
            -1400,
            1400
        )

    A.weather_menu_last_x = menu_x
    A.weather_menu_last_y = menu_y

    -- ---------------------------------
    -- MOUSE BRUSH
    -- ---------------------------------
    local mx, my =
        mouse_pos()

    local last_mx =
        tonumber(A.weather_mouse_x)
        or mx

    local last_my =
        tonumber(A.weather_mouse_y)
        or my

    local mdx =
        clamp(
            mx - last_mx,
            -70,
            70
        )

    local mdy =
        clamp(
            my - last_my,
            -70,
            70
        )

    A.weather_mouse_x = mx
    A.weather_mouse_y = my

    for i = 1, #bank do
        local p =
            bank[i]

        local dx =
            p.x - mx

        local dy =
            p.y - my

        local d2 =
            dx * dx
            + dy * dy

        local influence =
            42

        if d2 < influence * influence then
            local dist =
                math.sqrt(
                    math.max(
                        d2,
                        0.001
                    )
                )

            local strength =
                1
                - clamp(
                    dist / influence,
                    0,
                    1
                )

            -- Much stronger cursor momentum.
            p.vx =
                p.vx
                + mdx
                * (5.5 + strength * 7.5)
                * strength

            p.vy =
                p.vy
                + mdy
                * (2.8 + strength * 4.5)
                * strength

            -- Strong local repulsion, so even a slow mouse sweep pushes snow.
            p.vx =
                p.vx
                + (dx / dist)
                * 150
                * strength
                * dt

            p.vy =
                p.vy
                + (dy / dist)
                * 95
                * strength
                * dt
        end
    end

    -- ---------------------------------
    -- FREE PHYSICS
    -- ---------------------------------
    for i = 1, #bank do
        local p =
            bank[i]

        p.old_x = p.x
        p.old_y = p.y

        p.vy =
            (tonumber(p.vy) or 0)
            + 170 * dt

        -- Air drag only. Do NOT attach particles to the menu.
        p.vx =
            (tonumber(p.vx) or 0)
            * math.max(
                0,
                1 - 0.70 * dt
            )

        p.x =
            (tonumber(p.x) or 0)
            + p.vx * dt

        p.y =
            (tonumber(p.y) or 0)
            + p.vy * dt
    end

    -- ---------------------------------
    -- PARTICLE-PARTICLE COLLISION
    -- ---------------------------------
    for i = 1, #bank - 1 do
        local a =
            bank[i]

        for j = i + 1, #bank do
            local b =
                bank[j]

            local dx =
                b.x - a.x

            local dy =
                b.y - a.y

            local min_d =
                (a.r or 1)
                + (b.r or 1)

            local d2 =
                dx * dx
                + dy * dy

            if d2 > 0.0001
                and d2 < min_d * min_d
            then
                local d =
                    math.sqrt(d2)

                local nx =
                    dx / d

                local ny =
                    dy / d

                local push =
                    (min_d - d)
                    * 0.54

                a.x =
                    a.x
                    - nx * push

                a.y =
                    a.y
                    - ny * push

                b.x =
                    b.x
                    + nx * push

                b.y =
                    b.y
                    + ny * push

                local rel =
                    (b.vx - a.vx) * nx
                    + (b.vy - a.vy) * ny

                if rel < 0 then
                    local impulse =
                        -rel * 0.20

                    a.vx =
                        a.vx
                        - nx * impulse

                    a.vy =
                        a.vy
                        - ny * impulse

                    b.vx =
                        b.vx
                        + nx * impulse

                    b.vy =
                        b.vy
                        + ny * impulse
                end
            end
        end
    end

    -- ---------------------------------
    -- MENU ROOF COLLISION
    -- ---------------------------------
    for i = #bank, 1, -1 do
        local p =
            bank[i]

        local r =
            tonumber(p.r) or 1

        local inside_roof_x =
            p.x >= menu_x + r
            and p.x <= menu_x + menu_w - r

        local old_bottom =
            (p.old_y or p.y) + r

        local new_bottom =
            p.y + r

        local roof_contact =
            inside_roof_x
            and (
                -- Normal falling collision.
                (
                    old_bottom <= menu_y + 1
                    and new_bottom >= menu_y
                )
                -- Menu moved UP into the particle.
                or (
                    menu_vy < -15
                    and new_bottom > menu_y
                    and p.y < menu_y + r * 2.5
                )
            )

        if roof_contact then
            p.y =
                menu_y - r

            if menu_vy < -15 then
                -- Fast upward menu motion actually throws snow upward.
                p.vy =
                    math.min(
                        p.vy,
                        menu_vy * 0.82
                    )
                    - math.min(
                        55,
                        math.abs(menu_vy) * 0.06
                    )
            elseif p.vy > 0 then
                p.vy =
                    -p.vy * 0.10
            end

            -- Horizontal menu motion gives a little shove, but snow is not glued.
            p.vx =
                p.vx
                + menu_vx * 0.035

            -- Ground friction only while actually touching the roof.
            p.vx =
                p.vx
                * 0.84
        end

        -- When menu moves DOWN, the snow keeps its old world/screen position.
        -- Gravity then makes it fall back onto the roof naturally.

        if p.x < -45
            or p.x > screen_w + 45
            or p.y > screen_h + 45
        then
            table.remove(
                bank,
                i
            )
        end
    end

    -- ---------------------------------
    -- DRAW
    -- ---------------------------------
    if (A.weather_snow_alpha or 0) > 0.01 then
        for i = 1, #bank do
            local p =
                bank[i]

            local r =
                p.r or 1

            if p.x + r >= 0
                and p.x - r <= screen_w
                and p.y + r >= 0
                and p.y - r <= screen_h
            then
                local shade =
                    p.shade or 1

                circle_fill(
                    p.x,
                    p.y,
                    r,
                    {
                        0.88 * shade,
                        0.93 * shade,
                        1.00 * shade,
                        (p.a or 0.8)
                        * A.weather_snow_alpha
                    }
                )

                if r > 1.25 then
                    circle_fill(
                        p.x - r * 0.22,
                        p.y - r * 0.25,
                        r * 0.35,
                        {
                            1,
                            1,
                            1,
                            (p.a or 0.8)
                            * A.weather_snow_alpha
                            * 0.48
                        }
                    )
                end
            end
        end
    end

    if (
        S.visible ~= true
        or S.menu_snow ~= true
    )
        and (A.weather_snow_alpha or 0) < 0.015
    then
        A.weather_snow_bank = {}
        A.weather_mouse_x = nil
        A.weather_mouse_y = nil
        A.weather_menu_last_x = nil
        A.weather_menu_last_y = nil
    end
end

function FALLEN_DRAW_MENU_WEATHER(
    screen_w,
    screen_h,
    menu_x,
    menu_y,
    menu_w,
    menu_h
)
    if type(A.weather_snow) ~= "table" then A.weather_snow = {} end
    if type(A.weather_rain) ~= "table" then A.weather_rain = {} end
    if type(A.weather_splashes) ~= "table" then A.weather_splashes = {} end

    screen_w = math.max(1, tonumber(screen_w) or 1)
    screen_h = math.max(1, tonumber(screen_h) or 1)

    menu_x = tonumber(menu_x) or 0
    menu_y = tonumber(menu_y) or 0
    menu_w = tonumber(menu_w) or 0
    menu_h = tonumber(menu_h) or 0

    local old_transform =
        MENU_UI_TRANSFORM_ACTIVE

    MENU_UI_TRANSFORM_ACTIVE = false

    local now = tick()

    if A.weather_last_t == nil then
        A.weather_last_t = now
    end

    local dt =
        clamp(
            now - A.weather_last_t,
            0,
            0.05
        )

    A.weather_last_t = now

    A.weather_snow_alpha =
        exp_chase(
            A.weather_snow_alpha or 0,
            (
                S.visible == true
                and S.menu_snow == true
            ) and 1 or 0,
            4.0,
            dt
        )

    A.weather_rain_alpha =
        exp_chase(
            A.weather_rain_alpha or 0,
            (
                S.visible == true
                and S.menu_rain == true
            ) and 1 or 0,
            4.8,
            dt
        )

    A.weather_lightning_alpha =
        exp_chase(
            A.weather_lightning_alpha or 0,
            (
                S.visible == true
                and S.menu_lightning == true
            ) and 1 or 0,
            5.6,
            dt
        )

    A.weather_lightning_flash =
        math.max(
            0,
            (A.weather_lightning_flash or 0)
            - dt * 3.2
        )

    A.weather_lightning_life =
        math.max(
            0,
            (A.weather_lightning_life or 0)
            - dt
        )

    -- ---------------------------------
    -- SNOW
    -- ---------------------------------
    if S.visible == true
        and S.menu_snow == true
    then
        A.weather_snow_spawn =
            (A.weather_snow_spawn or 0)
            + dt * 14

        while A.weather_snow_spawn >= 1
            and #A.weather_snow < 28
        do
            A.weather_snow_spawn =
                A.weather_snow_spawn - 1

            FALLEN_WEATHER_SPAWN_SNOW(screen_w)
        end
    end

    for i = #A.weather_snow, 1, -1 do
        local p =
            A.weather_snow[i]

        local old_x =
            p.x

        local old_y =
            p.y

        p.y =
            p.y
            + p.vy * dt

        p.x =
            p.x
            + (
                p.vx
                + math.sin(now * 1.45 + p.phase) * 7
            ) * dt

        local landed =
            false

        -- Snow actually settles on the TOP edge of the menu.
        if menu_w > 0
            and menu_h > 0
            and old_y + p.r < menu_y
            and p.y + p.r >= menu_y
        then
            local denom =
                (p.y + p.r)
                - (old_y + p.r)

            local t =
                denom ~= 0
                and clamp(
                    (menu_y - (old_y + p.r))
                    / denom,
                    0,
                    1
                )
                or 1

            local hit_x =
                old_x
                + (p.x - old_x) * t

            if hit_x >= menu_x + 5
                and hit_x <= menu_x + menu_w - 5
            then
                FALLEN_WEATHER_ADD_SNOW_BANK(
                    hit_x,
                    menu_y,
                    p.r,
                    p.vx,
                    p.vy
                )

                table.remove(
                    A.weather_snow,
                    i
                )

                landed = true
            end
        end

        if not landed then
            if p.y > screen_h + 8
                or p.x < -12
                or p.x > screen_w + 12
            then
                table.remove(
                    A.weather_snow,
                    i
                )
            elseif A.weather_snow_alpha > 0.01
                and p.y - p.r >= 2
                and p.y + p.r <= screen_h - 2
                and p.x - p.r >= 2
                and p.x + p.r <= screen_w - 2
                and not (
                    menu_w > 0
                    and menu_h > 0
                    and p.x + p.r >= menu_x
                    and p.x - p.r <= menu_x + menu_w
                    and p.y + p.r >= menu_y
                    and p.y - p.r <= menu_y + menu_h
                )
            then
                circle_fill(
                    p.x,
                    p.y,
                    p.r,
                    {
                        0.90,
                        0.94,
                        1.00,
                        p.a
                        * A.weather_snow_alpha
                        * 0.82
                    }
                )

                if p.r > 1.30 then
                    circle_fill(
                        p.x - 0.45,
                        p.y - 0.45,
                        p.r * 0.38,
                        {
                            1,
                            1,
                            1,
                            p.a
                            * A.weather_snow_alpha
                            * 0.52
                        }
                    )
                end
            end
        end
    end

    -- Update/draw accumulated snow after new flakes have landed.
    FALLEN_WEATHER_UPDATE_SNOW_BANK(
        dt,
        menu_x,
        menu_y,
        menu_w,
        menu_h,
        screen_w,
        screen_h
    )

    -- Once disabled, old flakes are allowed to fade out naturally,
    -- then the table is cleared.
    if (
        S.visible ~= true
        or S.menu_snow ~= true
    )
        and A.weather_snow_alpha < 0.015
    then
        A.weather_snow = {}
        A.weather_snow_spawn = 0
    end

    -- ---------------------------------
    -- RAIN
    -- ---------------------------------
    if S.visible == true
        and S.menu_rain == true
    then
        A.weather_rain_spawn =
            (A.weather_rain_spawn or 0)
            + dt * 34

        while A.weather_rain_spawn >= 1
            and #A.weather_rain < 64
        do
            A.weather_rain_spawn =
                A.weather_rain_spawn - 1

            FALLEN_WEATHER_SPAWN_RAIN(screen_w)
        end
    end

    for i = #A.weather_rain, 1, -1 do
        local p =
            A.weather_rain[i]

        local old_x =
            p.x

        local old_y =
            p.y

        local old_tip_y =
            old_y + p.len

        p.y =
            p.y
            + p.speed * dt

        p.x =
            p.x
            + p.drift * dt

        local new_tip_y =
            p.y + p.len

        local menu_right =
            menu_x + menu_w

        local menu_bottom =
            menu_y + menu_h

        local collided = false

        -- TOP EDGE COLLISION:
        -- rain falls behind the UI and splashes when it reaches the menu roof.
        if menu_w > 0
            and menu_h > 0
            and old_tip_y < menu_y
            and new_tip_y >= menu_y
        then
            local denom =
                new_tip_y - old_tip_y

            local t =
                denom ~= 0
                and clamp(
                    (menu_y - old_tip_y)
                    / denom,
                    0,
                    1
                )
                or 1

            local hit_x =
                old_x
                + (p.x - old_x) * t

            if hit_x >= menu_x + 8
                and hit_x <= menu_right - 8
            then
                if A.weather_rain_alpha > 0.08 then
                    FALLEN_WEATHER_SPLASH(
                        hit_x,
                        menu_y - 1,
                        0,
                        -1
                    )
                end

                collided = true
            end
        end

        -- RIGHT EDGE COLLISION:
        -- drops drift to the left, so some can strike the menu's right wall.
        if not collided
            and menu_w > 0
            and menu_h > 0
            and old_x > menu_right
            and p.x <= menu_right
        then
            local denom =
                old_x - p.x

            local t =
                denom ~= 0
                and clamp(
                    (old_x - menu_right)
                    / denom,
                    0,
                    1
                )
                or 1

            local hit_y =
                old_tip_y
                + (new_tip_y - old_tip_y) * t

            if hit_y >= menu_y + 8
                and hit_y <= menu_bottom - 8
            then
                if A.weather_rain_alpha > 0.08 then
                    FALLEN_WEATHER_SPLASH(
                        menu_right + 1,
                        hit_y,
                        1,
                        0
                    )
                end

                collided = true
            end
        end

        if collided then
            table.remove(
                A.weather_rain,
                i
            )
        elseif p.y > screen_h + 30
            or p.x < -35
            or p.x > screen_w + 35
        then
            table.remove(
                A.weather_rain,
                i
            )
        elseif A.weather_rain_alpha > 0.01
            and p.y >= -4
            and p.y <= screen_h + 4
        then
            local tail_dx =
                (p.drift / p.speed)
                * p.len

            line(
                p.x - tail_dx,
                p.y - p.len,
                p.x,
                p.y,
                {
                    0.56,
                    0.72,
                    0.94,
                    p.a
                    * A.weather_rain_alpha
                },
                0.85
            )
        end
    end

    if (
        S.visible ~= true
        or S.menu_rain ~= true
    )
        and A.weather_rain_alpha < 0.015
    then
        A.weather_rain = {}
        A.weather_rain_spawn = 0
    end

    -- ---------------------------------
    -- LIGHTNING
    -- ---------------------------------
    if S.visible == true
        and S.menu_lightning == true
        and (A.weather_lightning_alpha or 0) > 0.02
    then
        if A.weather_lightning_timer == nil then
            A.weather_lightning_timer =
                FALLEN_WEATHER_RAND(
                    2.0,
                    4.4
                )
        end

        A.weather_lightning_timer =
            A.weather_lightning_timer
            - dt

        if A.weather_lightning_timer <= 0 then
            A.weather_lightning_timer =
                FALLEN_WEATHER_RAND(
                    2.0,
                    4.6
                )

            A.weather_lightning_flash =
                FALLEN_WEATHER_RAND(
                    0.80,
                    1.00
                )

            local life =
                FALLEN_WEATHER_RAND(
                    0.50,
                    3.00
                )

            A.weather_lightning_life =
                life

            A.weather_lightning_max_life =
                life

            -- Prefer free space to the left/right of the menu.
            local margin = 14

            local left_space =
                menu_x - margin

            local right_start =
                menu_x + menu_w + margin

            local left_ok =
                left_space > 70

            local right_ok =
                right_start < screen_w - 70

            local target_x

            local function pick_target_x()
                if left_ok
                    and right_ok
                then
                    if math.random() < 0.5 then
                        return
                            FALLEN_WEATHER_RAND(
                                margin,
                                left_space
                            )
                    end

                    return
                        FALLEN_WEATHER_RAND(
                            right_start,
                            screen_w - margin
                        )
                elseif left_ok then
                    return
                        FALLEN_WEATHER_RAND(
                            margin,
                            left_space
                        )
                elseif right_ok then
                    return
                        FALLEN_WEATHER_RAND(
                            right_start,
                            screen_w - margin
                        )
                end

                return
                    FALLEN_WEATHER_RAND(
                        margin,
                        screen_w - margin
                    )
            end

            target_x = pick_target_x()

            local last_x =
                tonumber(A.weather_lightning_last_x)

            if last_x ~= nil then
                local min_gap =
                    math.max(
                        90,
                        screen_w * 0.16
                    )

                for attempt = 1, 8 do
                    if math.abs(target_x - last_x) >= min_gap then
                        break
                    end

                    target_x =
                        pick_target_x()
                end

                -- If space is tight, still nudge away from the previous strike.
                if math.abs(target_x - last_x) < min_gap then
                    if target_x <= last_x then
                        target_x =
                            clamp(
                                last_x - min_gap,
                                margin,
                                screen_w - margin
                            )
                    else
                        target_x =
                            clamp(
                                last_x + min_gap,
                                margin,
                                screen_w - margin
                            )
                    end
                end
            end

            A.weather_lightning_last_x =
                target_x

            local x =
                clamp(
                    target_x
                    + FALLEN_WEATHER_RAND(
                        -45,
                        45
                    ),
                    8,
                    screen_w - 8
                )

            local y = -12

            local pts = {
                x,
                y
            }

            -- More segments because the bolt now crosses the WHOLE screen.
            local segments =
                math.random(
                    12,
                    18
                )

            for s = 1, segments do
                local t =
                    s / segments

                local target_y =
                    screen_h * t

                y =
                    target_y
                    + FALLEN_WEATHER_RAND(
                        -10,
                        10
                    )

                x =
                    x
                    + FALLEN_WEATHER_RAND(
                        -22,
                        22
                    )

                -- Slowly pull the random walk back toward the strike column.
                x =
                    x
                    + (target_x - x)
                    * 0.18

                if s == segments then
                    x = target_x
                    y = screen_h + 10
                end

                pts[#pts + 1] = x
                pts[#pts + 1] = y
            end

            A.weather_lightning_points =
                pts
        end
    elseif (A.weather_lightning_alpha or 0) < 0.02 then
        A.weather_lightning_timer = nil
        A.weather_lightning_points = nil
        A.weather_lightning_life = 0
        A.weather_lightning_max_life = 0
        A.weather_lightning_last_x = nil
        A.weather_lightning_flash = 0
    end

    if (A.weather_lightning_flash or 0) > 0.01 then
        local flash_a =
            (A.weather_lightning_flash or 0)
            * (A.weather_lightning_alpha or 0)

        local c = {
            0.72,
            0.82,
            1.00,
            0.12 * flash_a
        }

        -- Flash the whole SCREEN around the menu, but keep the menu itself clean.
        if menu_y > 0 then
            fill(0, 0, screen_w, menu_y, c)
        end

        local bottom_y = menu_y + menu_h
        if bottom_y < screen_h then
            fill(0, bottom_y, screen_w, screen_h - bottom_y, c)
        end

        if menu_x > 0 and menu_h > 0 then
            fill(0, menu_y, menu_x, menu_h, c)
        end

        local right_x = menu_x + menu_w
        if right_x < screen_w and menu_h > 0 then
            fill(right_x, menu_y, screen_w - right_x, menu_h, c)
        end
    end

    if (A.weather_lightning_life or 0) > 0
        and type(A.weather_lightning_points) == "table"
    then
        local pts = A.weather_lightning_points
        local life_max =
            math.max(
                0.001,
                tonumber(A.weather_lightning_max_life) or 1
            )

        local life_t =
            clamp(
                (A.weather_lightning_life or 0)
                / life_max,
                0,
                1
            )

        -- Long strikes remain visible, but smoothly fade instead of staying
        -- at full brightness for the whole 0.5-3 second lifetime.
        local a =
            smooth01(life_t)
            * (A.weather_lightning_alpha or 0)

        for i = 1, #pts - 3, 2 do
            local x1 = pts[i]
            local y1 = pts[i + 1]
            local x2 = pts[i + 2]
            local y2 = pts[i + 3]

            line(
                x1,
                y1,
                x2,
                y2,
                { 0.55, 0.76, 1.00, 0.30 * a },
                4
            )

            line(
                x1,
                y1,
                x2,
                y2,
                { 0.88, 0.95, 1.00, 0.85 * a },
                1.6
            )
        end
    end

    -- ---------------------------------
    -- IMPACT SPLASHES
    -- ---------------------------------
    for i = #A.weather_splashes, 1, -1 do
        local p =
            A.weather_splashes[i]

        p.life =
            p.life - dt

        if p.life <= 0 then
            table.remove(
                A.weather_splashes,
                i
            )
        else
            p.x =
                p.x
                + p.vx * dt

            p.y =
                p.y
                + p.vy * dt

            p.vy =
                p.vy
                + 210 * dt

            local life_a =
                clamp(
                    p.life
                    / math.max(
                        0.001,
                        p.max_life
                    ),
                    0,
                    1
                )

            if p.x >= 1
                and p.x <= screen_w - 1
                and p.y >= 1
                and p.y <= screen_h - 1
            then
                line(
                    p.x,
                    p.y,
                    p.x - p.vx * 0.020,
                    p.y - p.vy * 0.020,
                    {
                        0.66,
                        0.80,
                        1.00,
                        p.a
                        * life_a
                        * A.weather_rain_alpha
                    },
                    0.75
                )
            end
        end
    end

    MENU_UI_TRANSFORM_ACTIVE =
        old_transform
end

function FALLEN_BT_STYLE_DROPDOWN_STEP()
    local now = tick()

    if A.bullet_tracer_style_last_t == nil then
        A.bullet_tracer_style_last_t = now
    end

    local dt =
        clamp(
            now - A.bullet_tracer_style_last_t,
            0,
            0.05
        )

    A.bullet_tracer_style_last_t = now

    local target =
        A.bullet_tracer_style_open
        and 1
        or 0

    local speed =
        target > (A.bullet_tracer_style_anim or 0)
        and 16
        or 12

    A.bullet_tracer_style_anim =
        exp_chase(
            A.bullet_tracer_style_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.bullet_tracer_style_anim or 0)
        - target
    ) < 0.0015
    then
        A.bullet_tracer_style_anim = target
    end

    return
        clamp(
            A.bullet_tracer_style_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_BT_STYLE_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        FALLEN_BT_STYLE_DROPDOWN_STEP()

    if anim <= 0.004
        and not A.bullet_tracer_style_open
    then
        return false
    end

    local options = {
        "Neon",
        "Lightning",
        "Rainbow",
        "Water",
        "Lava",
    }

    local item_h = 27
    local full_h =
        #options * item_h

    local visible_h =
        full_h
        * ease_out_cubic(anim)

    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(
        x,
        y,
        w,
        panel_h,
        7,
        0.9
    )

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy =
            y + (i - 1) * item_h

        local reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(
                    S.bullet_tracer_style
                    or "Neon"
                ) == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "tracer_style:"
                    .. tostring(option),
                    item_hot,
                    selected
                        and C.text
                        or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.bullet_tracer_style_open
            then
                S.bullet_tracer_style = option
                A.bullet_tracer_style_open = false
                return true
            end
        end
    end

    return panel_hot
end

function FALLEN_BT_ANIMATION_DROPDOWN_STEP()
    local now = tick()

    if A.bullet_tracer_animation_last_t == nil then
        A.bullet_tracer_animation_last_t = now
    end

    local dt =
        clamp(
            now - A.bullet_tracer_animation_last_t,
            0,
            0.05
        )

    A.bullet_tracer_animation_last_t = now

    local target =
        A.bullet_tracer_animation_open
        and 1
        or 0

    local speed =
        target > (A.bullet_tracer_animation_anim or 0)
        and 16
        or 12

    A.bullet_tracer_animation_anim =
        exp_chase(
            A.bullet_tracer_animation_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.bullet_tracer_animation_anim or 0)
        - target
    ) < 0.0015
    then
        A.bullet_tracer_animation_anim = target
    end

    return
        clamp(
            A.bullet_tracer_animation_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_BT_ANIMATION_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        FALLEN_BT_ANIMATION_DROPDOWN_STEP()

    if anim <= 0.004
        and not A.bullet_tracer_animation_open
    then
        return false
    end

    local options = {
        "None",
        "Sway",
        "Wave",
    }

    local item_h = 27
    local full_h =
        #options * item_h

    local visible_h =
        full_h
        * ease_out_cubic(anim)

    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(
        x,
        y,
        w,
        panel_h,
        7,
        0.9
    )

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy =
            y + (i - 1) * item_h

        local reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(
                    S.bullet_tracer_animation
                    or "None"
                ) == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "tracer_animation:"
                    .. tostring(option),
                    item_hot,
                    selected
                        and C.text
                        or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.bullet_tracer_animation_open
            then
                S.bullet_tracer_animation = option
                A.bullet_tracer_animation_open = false
                return true
            end
        end
    end

    return panel_hot
end


function FALLEN_HITFX_STYLE_DROPDOWN_STEP()
    local now = tick()

    if A.hit_effect_style_last_t == nil then
        A.hit_effect_style_last_t = now
    end

    local dt =
        clamp(
            now - A.hit_effect_style_last_t,
            0,
            0.05
        )

    A.hit_effect_style_last_t = now

    local target =
        A.hit_effect_style_open
        and 1
        or 0

    local speed =
        target > (A.hit_effect_style_anim or 0)
        and 16
        or 12

    A.hit_effect_style_anim =
        exp_chase(
            A.hit_effect_style_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.hit_effect_style_anim or 0)
        - target
    ) < 0.0015
    then
        A.hit_effect_style_anim = target
    end

    return
        clamp(
            A.hit_effect_style_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_HITFX_STYLE_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        FALLEN_HITFX_STYLE_DROPDOWN_STEP()

    if anim <= 0.004
        and not A.hit_effect_style_open
    then
        return false
    end

    local options = {
        "Spark",
        "SmokeRing",
        "particles.js",
        "Idk",
        "Cosmos",
        "Ice",
        "Crystal",
    }

    local item_h = 27
    local full_h =
        #options * item_h

    local visible_h =
        full_h
        * ease_out_cubic(anim)

    local panel_h =
        math.max(
            2,
            visible_h
        )

    FALLEN_POPUP_GLOW(
        x,
        y,
        w,
        panel_h,
        7,
        0.9
    )

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy =
            y + (i - 1) * item_h

        local reveal =
            clamp(
                (
                    visible_h
                    - (i - 1) * item_h
                )
                / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(
                    S.hit_effect_style
                    or "Spark"
                ) == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "hitfx_style:"
                    .. tostring(option),
                    item_hot,
                    selected
                        and C.text
                        or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.hit_effect_style_open
            then
                S.hit_effect_style = option
                A.hit_effect_style_open = false
                return true
            end
        end
    end

    return panel_hot
end

function FALLEN_DRAW_VISUALS_MAIN_PAGE(
    mx,
    my,
    clicked,
    lmb,
    rmb_clicked,
    x,
    y,
    w
)
    local card_w =
        math.floor(
            w * 0.48
        )

    local dropdown_open =
        A.bullet_tracer_style_open
        or (A.bullet_tracer_style_anim or 0) > 0.02
        or A.bullet_tracer_animation_open
        or (A.bullet_tracer_animation_anim or 0) > 0.02
        or A.hit_effect_style_open
        or (A.hit_effect_style_anim or 0) > 0.02


    -- Damage Numbers and World Weather were removed from this page.
    A.damage_numbers_settings_open = false
    A.world_rain_settings_open = false
    A.world_thunder_settings_open = false

    local controls_clicked =
        clicked
        and not dropdown_open
        and not FALLEN_ANY_DROPDOWN_MODAL_ACTIVE()
        and not A.world_color_picker_open

    section_title(
        x,
        y,
        "Bullet Tracers"
    )

    card(
        x,
        y + 25,
        card_w,
        337,
        11
    )

    toggle_row(
        mx,
        my,
        controls_clicked,
        x,
        y + 32,
        card_w,
        "Bullet Tracers",
        "bullet_tracer_enabled",
        false
    )

    line(
        x + 12,
        y + 72,
        x + card_w - 12,
        y + 72,
        C.divider,
        1
    )

    local style_y = y + 73

    local style_box_w =
        math.min(
            156,
            card_w * 0.55
        )

    local style_box_x =
        x + card_w - style_box_w - 12

    local style_box_y =
        style_y + 8

    local style_box_hot =
        hover(
            mx,
            my,
            style_box_x,
            style_box_y,
            style_box_w,
            25
        )

    text(
        x + 13,
        style_y + 14,
        "Tracer Style",
        FALLEN_HOVER_TEXT(
            "tracer_style_label",
            row_hover(
                mx,
                my,
                x,
                style_y,
                card_w,
                41
            ),
            C.text
        )
    )

    rounded_fill(
        style_box_x,
        style_box_y,
        style_box_w,
        25,
        6,
        style_box_hot
            and { 0.110, 0.115, 0.135, 1 }
            or C.toggle_off
    )

    local tracer_style_display =
        tostring(
            S.bullet_tracer_style
            or "Neon"
        )

    if tracer_style_display == "Wave Lightning" then
        tracer_style_display = "Lightning"
    elseif tracer_style_display == "Gradient Laser" then
        tracer_style_display = "Rainbow"
    elseif tracer_style_display == "Lightning V2"
        or tracer_style_display == "Galaxy"
        or tracer_style_display == "Cosmo"
    then
        tracer_style_display = "Neon"
    end

    text(
        style_box_x + 10,
        style_box_y + 7,
        tracer_style_display,
        FALLEN_HOVER_TEXT(
            "tracer_style_value",
            style_box_hot,
            C.text
        )
    )

    text(
        style_box_x + style_box_w - 18,
        style_box_y + 7,
        A.bullet_tracer_style_open
            and "^"
            or "v",
        C.text_dim
    )

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "bullet_tracer_style_open"
        )
        and style_box_hot
        and not A.world_color_picker_open
        and not A.world_thunder_settings_open
        and not A.world_rain_settings_open
    then
        A.bullet_tracer_style_open =
            not A.bullet_tracer_style_open

        if A.bullet_tracer_style_open then
            A.hit_effect_style_open = false
            A.bullet_tracer_animation_open = false
        end

        numeric_stop(true)
    end

    line(
        x + 12,
        y + 113,
        x + card_w - 12,
        y + 113,
        C.divider,
        1
    )

    local animation_y = y + 114

    local animation_box_w =
        math.min(
            156,
            card_w * 0.55
        )

    local animation_box_x =
        x + card_w - animation_box_w - 12

    local animation_box_y =
        animation_y + 8

    local animation_box_hot =
        hover(
            mx,
            my,
            animation_box_x,
            animation_box_y,
            animation_box_w,
            25
        )

    text(
        x + 13,
        animation_y + 14,
        "Animation",
        FALLEN_HOVER_TEXT(
            "tracer_animation_label",
            row_hover(
                mx,
                my,
                x,
                animation_y,
                card_w,
                41
            ),
            C.text
        )
    )

    rounded_fill(
        animation_box_x,
        animation_box_y,
        animation_box_w,
        25,
        6,
        animation_box_hot
            and { 0.110, 0.115, 0.135, 1 }
            or C.toggle_off
    )

    text(
        animation_box_x + 10,
        animation_box_y + 7,
        tostring(
            S.bullet_tracer_animation
            or "None"
        ),
        FALLEN_HOVER_TEXT(
            "tracer_animation_value",
            animation_box_hot,
            C.text
        )
    )

    text(
        animation_box_x + animation_box_w - 18,
        animation_box_y + 7,
        A.bullet_tracer_animation_open
            and "^"
            or "v",
        C.text_dim
    )

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "bullet_tracer_animation_open"
        )
        and animation_box_hot
        and not A.world_color_picker_open
        and not A.world_thunder_settings_open
        and not A.world_rain_settings_open
    then
        A.bullet_tracer_animation_open =
            not A.bullet_tracer_animation_open

        if A.bullet_tracer_animation_open then
            A.bullet_tracer_style_open = false
            A.hit_effect_style_open = false
        end

        numeric_stop(true)
    end

    line(
        x + 12,
        y + 154,
        x + card_w - 12,
        y + 154,
        C.divider,
        1
    )

    local color_row_y = y + 155

    local color_hot =
        row_hover(
            mx,
            my,
            x,
            color_row_y,
            card_w,
            41
        )

    text(
        x + 13,
        color_row_y + 14,
        "Tracer Color",
        FALLEN_HOVER_TEXT(
            "bullet_tracer_color",
            color_hot,
            C.text
        )
    )

    local swatch_w = 18
    local swatch_h = 18
    local swatch_x = x + card_w - 40
    local swatch_y = color_row_y + 11

    fallen_color_swatch(swatch_x, swatch_y,
        swatch_w, swatch_h, FALLEN_BT_COLOR())

    local swatch_hot =
        hover(
            mx,
            my,
            swatch_x,
            swatch_y,
            swatch_w,
            swatch_h
        )

    if controls_clicked
        and swatch_hot
    then
        FALLEN_COLOR_INPUT_STOP(true)

        if A.world_color_picker_open
            and A.world_color_picker_key == "bullet_tracer"
        then
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
        else
            A.world_color_picker_key = "bullet_tracer"
            A.world_color_picker_open = true
            A.world_color_picker_drag = nil

            A.world_color_picker_anchor_x =
                FALLEN_UI_X(swatch_x)

            A.world_color_picker_anchor_y =
                FALLEN_UI_Y(swatch_y)

            A.world_color_picker_anchor_w =
                FALLEN_UI_LEN(swatch_w)

            A.world_color_picker_anchor_h =
                FALLEN_UI_LEN(swatch_h)
        end

        numeric_stop(true)
    end

    line(
        x + 12,
        y + 195,
        x + card_w - 12,
        y + 195,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        y + 196,
        card_w,
        "Tracer Life",
        "bullet_tracer_life",
        0.10,
        8.0
    )

    line(
        x + 12,
        y + 236,
        x + card_w - 12,
        y + 236,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        y + 237,
        card_w,
        "Thickness",
        "bullet_tracer_thickness",
        1,
        6
    )

    line(
        x + 12,
        y + 277,
        x + card_w - 12,
        y + 277,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        x,
        y + 278,
        card_w,
        "Reveal",
        "bullet_tracer_reveal",
        0.03,
        1.50
    )

    line(
        x + 12,
        y + 318,
        x + card_w - 12,
        y + 318,
        C.divider,
        1
    )

    toggle_row(
        mx,
        my,
        controls_clicked,
        x,
        y + 319,
        card_w,
        "Image Tracer Test x5",
        "bullet_tracer_image_test_enabled",
        false
    )

    local right_x =
        x + card_w + 18

    local right_w =
        math.max(
            220,
            w - card_w - 18
        )

    section_title(
        right_x,
        y,
        "Hit Effects"
    )

    card(
        right_x,
        y + 25,
        right_w,
        137,
        11
    )

    toggle_row(
        mx,
        my,
        controls_clicked,
        right_x,
        y + 32,
        right_w,
        "Hit Effects",
        "hit_effect_enabled",
        false
    )

    line(
        right_x + 12,
        y + 72,
        right_x + right_w - 12,
        y + 72,
        C.divider,
        1
    )

    local hit_style_y =
        y + 73

    local hit_style_box_w =
        math.min(
            164,
            right_w * 0.60
        )

    local hit_style_box_x =
        right_x
        + right_w
        - hit_style_box_w
        - 12

    local hit_style_box_y =
        hit_style_y + 8

    local hit_style_box_hot =
        hover(
            mx,
            my,
            hit_style_box_x,
            hit_style_box_y,
            hit_style_box_w,
            25
        )

    text(
        right_x + 13,
        hit_style_y + 14,
        "Hit Effect Style",
        FALLEN_HOVER_TEXT(
            "hitfx_style_label",
            row_hover(
                mx,
                my,
                right_x,
                hit_style_y,
                right_w,
                41
            ),
            C.text
        )
    )

    rounded_fill(
        hit_style_box_x,
        hit_style_box_y,
        hit_style_box_w,
        25,
        6,
        hit_style_box_hot
            and { 0.110, 0.115, 0.135, 1 }
            or C.toggle_off
    )

    text(
        hit_style_box_x + 10,
        hit_style_box_y + 7,
        tostring(
            S.hit_effect_style
            or "Spark"
        ),
        FALLEN_HOVER_TEXT(
            "hitfx_style_value",
            hit_style_box_hot,
            C.text
        )
    )

    text(
        hit_style_box_x + hit_style_box_w - 18,
        hit_style_box_y + 7,
        A.hit_effect_style_open
            and "^"
            or "v",
        C.text_dim
    )

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "hit_effect_style_open"
        )
        and hit_style_box_hot
        and not A.world_color_picker_open
        and not A.world_thunder_settings_open
        and not A.world_rain_settings_open
    then
        A.hit_effect_style_open =
            not A.hit_effect_style_open

        if A.hit_effect_style_open then
            A.bullet_tracer_style_open = false
            A.bullet_tracer_animation_open = false
        end

        numeric_stop(true)
    end

    line(
        right_x + 12,
        y + 113,
        right_x + right_w - 12,
        y + 113,
        C.divider,
        1
    )

    slider_row(
        mx,
        my,
        controls_clicked,
        lmb,
        right_x,
        y + 114,
        right_w,
        "Hit Effect Size",
        "hit_effect_size",
        0.25,
        1.50
    )

    -- Damage Numbers and World Weather removed.

    local dropdown_hot =
        FALLEN_DRAW_BT_STYLE_DROPDOWN(
            mx,
            my,
            clicked
                and not A.world_color_picker_open,
            style_box_x,
            style_box_y + 30,
            style_box_w
        )

    if clicked
        and A.bullet_tracer_style_open
        and not style_box_hot
        and not dropdown_hot
        and not A.world_color_picker_open
    then
        A.bullet_tracer_style_open = false
    end

    local animation_dropdown_hot =
        FALLEN_DRAW_BT_ANIMATION_DROPDOWN(
            mx,
            my,
            clicked
                and not A.world_color_picker_open,
            animation_box_x,
            animation_box_y + 30,
            animation_box_w
        )

    if clicked
        and A.bullet_tracer_animation_open
        and not animation_box_hot
        and not animation_dropdown_hot
        and not A.world_color_picker_open
    then
        A.bullet_tracer_animation_open = false
    end

    local hit_dropdown_hot =
        FALLEN_DRAW_HITFX_STYLE_DROPDOWN(
            mx,
            my,
            clicked
                and not A.world_color_picker_open,
            hit_style_box_x,
            hit_style_box_y + 30,
            hit_style_box_w
        )

    if clicked
        and A.hit_effect_style_open
        and not hit_style_box_hot
        and not hit_dropdown_hot
        and not A.world_color_picker_open
    then
        A.hit_effect_style_open = false
    end


end

-- =========================================================
-- Clickable custom-avatar editor
-- =========================================================
function FALLEN_AVATAR_EDITOR_CLEAN_PATH(path)
    if type(path) ~= "string" then
        return nil
    end

    path =
        string.gsub(
            path,
            "[\r\n]+",
            ""
        )

    path =
        string.gsub(
            path,
            "^%s+",
            ""
        )

    path =
        string.gsub(
            path,
            "%s+$",
            ""
        )

    path =
        string.gsub(
            path,
            '^"',
            ""
        )

    path =
        string.gsub(
            path,
            '"$',
            ""
        )

    if path == "" then
        return nil
    end

    return path
end

function FALLEN_AVATAR_EDITOR_FILENAME(path)
    path =
        tostring(
            path
            or ""
        )

    local name =
        string.match(
            path,
            "([^\\/]+)$"
        )

    return
        name
        or path
        or ""
end

function FALLEN_AVATAR_EDITOR_PATH_SUPPORTED(path)
    local p =
        string.lower(
            tostring(
                path
                or ""
            )
        )

    return
        string.match(p, "%.png$")
        or string.match(p, "%.jpg$")
        or string.match(p, "%.jpeg$")
        or string.match(p, "%.bmp$")
        or string.match(p, "%.gif$")
        or string.match(p, "%.tga$")
end

function FALLEN_AVATAR_EDITOR_UNLOAD_CANDIDATE()
    local h =
        A.avatar_editor_candidate_handle

    if not h then
        return
    end

    if Drawing
        and type(Drawing.UnloadImage) == "function"
    then
        pcall(
            Drawing.UnloadImage,
            h
        )
    end

    A.avatar_editor_candidate_handle = nil
    A.avatar_editor_candidate_path = nil
end

function FALLEN_AVATAR_EDITOR_LOAD_PATH(path)
    path =
        FALLEN_AVATAR_EDITOR_CLEAN_PATH(
            path
        )

    if not path then
        A.avatar_editor_status =
            "No file selected"
        return false
    end

    if not FALLEN_AVATAR_EDITOR_PATH_SUPPORTED(
        path
    ) then
        A.avatar_editor_status =
            "Unsupported image format"
        return false
    end

    if type(exists_file) == "function" then
        local ok_exists, exists =
            pcall(
                exists_file,
                path
            )

        if not ok_exists
            or exists ~= true
        then
            A.avatar_editor_status =
                "File not found"
            return false
        end
    end

    local handle = nil

    pcall(function()
        if Drawing
            and type(Drawing.LoadImageFromFile) == "function"
        then
            handle =
                Drawing.LoadImageFromFile(
                    path
                )
        elseif type(LoadImage) == "function" then
            handle =
                LoadImage(
                    path
                )
        end
    end)

    if not handle then
        A.avatar_editor_status =
            "Could not load image"
        return false
    end

    FALLEN_AVATAR_EDITOR_UNLOAD_CANDIDATE()

    A.avatar_editor_candidate_handle =
        handle

    A.avatar_editor_candidate_path =
        path

    A.avatar_editor_status =
        FALLEN_AVATAR_EDITOR_FILENAME(
            path
        )

    return true
end

function FALLEN_AVATAR_EDITOR_FOLDER()
    FALLEN_CUSTOM_AVATAR_ENSURE_FOLDER()

    return
        "C:\\blueberry\\scripts\\avatar\\"
end

function FALLEN_AVATAR_EDITOR_IS_INTERNAL_IMAGE(path)
    local name =
        string.lower(
            FALLEN_AVATAR_EDITOR_FILENAME(
                path
            )
        )

    return
        name == "avatar_saved.bmp"
        or string.match(
            name,
            "^avatar_crop_preview_"
        ) ~= nil
end

function FALLEN_AVATAR_EDITOR_ACCEPT_IMAGE_PATH(path)
    path =
        FALLEN_AVATAR_EDITOR_CLEAN_PATH(
            path
        )

    if not path
        or not FALLEN_AVATAR_EDITOR_PATH_SUPPORTED(path)
        or FALLEN_AVATAR_EDITOR_IS_INTERNAL_IMAGE(path)
    then
        return nil
    end

    if type(exists_file) == "function" then
        local ok, exists =
            pcall(
                exists_file,
                path
            )

        if not ok
            or exists ~= true
        then
            return nil
        end
    end

    return path
end

function FALLEN_AVATAR_EDITOR_TABLE_FIND_IMAGE(list, base)
    if type(list) ~= "table" then
        return nil
    end

    for _, value in pairs(list) do
        local path = nil

        if type(value) == "string" then
            path = value
        elseif type(value) == "table" then
            path =
                value.path
                or value.Path
                or value.file
                or value.File
                or value.name
                or value.Name
                or value[1]
        end

        if type(path) == "string" then
            if not string.find(path, "[\\/]", 1) then
                path =
                    base
                    .. path
            end

            path =
                FALLEN_AVATAR_EDITOR_ACCEPT_IMAGE_PATH(
                    path
                )

            if path then
                return path
            end
        end
    end

    return nil
end

function FALLEN_AVATAR_EDITOR_FIND_FOLDER_IMAGE()
    local base =
        FALLEN_AVATAR_EDITOR_FOLDER()

    -- Prefer a real directory-listing API if this Blueberry build has one.
    local probes = {}

    if type(list_files) == "function" then
        probes[#probes + 1] = {
            fn = list_files,
            owner = nil,
        }
    end

    if type(get_files) == "function" then
        probes[#probes + 1] = {
            fn = get_files,
            owner = nil,
        }
    end

    if filesystem then
        if type(filesystem.list_files) == "function" then
            probes[#probes + 1] = {
                fn = filesystem.list_files,
                owner = filesystem,
            }
        end

        if type(filesystem.list) == "function" then
            probes[#probes + 1] = {
                fn = filesystem.list,
                owner = filesystem,
            }
        end
    end

    if fs then
        if type(fs.list_files) == "function" then
            probes[#probes + 1] = {
                fn = fs.list_files,
                owner = fs,
            }
        end

        if type(fs.list) == "function" then
            probes[#probes + 1] = {
                fn = fs.list,
                owner = fs,
            }
        end
    end

    for _, probe in ipairs(probes) do
        local ok, list = false, nil

        if probe.owner then
            ok, list =
                pcall(
                    probe.fn,
                    probe.owner,
                    base
                )

            if not ok then
                ok, list =
                    pcall(
                        probe.fn,
                        base
                    )
            end
        else
            ok, list =
                pcall(
                    probe.fn,
                    base
                )
        end

        if ok then
            local path =
                FALLEN_AVATAR_EDITOR_TABLE_FIND_IMAGE(
                    list,
                    base
                )

            if path then
                return path
            end
        end
    end

    -- Lightweight Windows fallback: enumerate names only when Reload Image
    -- is pressed. Nothing is launched when the editor itself opens.
    if type(write_file) == "function"
        and type(read_file) == "function"
        and os
        and type(os.execute) == "function"
    then
        -- Enumeration temporary files live outside the avatar folder.
        local list_path =
            "C:\\blueberry\\scripts\\fallen_avatar_list.tmp"

        local cmd_path =
            "C:\\blueberry\\scripts\\fallen_avatar_scan.cmd"

        local command =
            "@echo off\r\n"
            .. "dir /b /a-d /o-d \""
            .. base
            .. "\" > \""
            .. list_path
            .. "\"\r\n"

        local ok_cmd =
            pcall(
                write_file,
                cmd_path,
                command
            )

        if ok_cmd then
            pcall(
                os.execute,
                'cmd.exe /c "'
                .. cmd_path
                .. '"'
            )

            local ok_list, raw =
                pcall(
                    read_file,
                    list_path
                )

            if ok_list
                and type(raw) == "string"
            then
                for name in string.gmatch(
                    raw,
                    "[^\r\n]+"
                ) do
                    local path =
                        FALLEN_AVATAR_EDITOR_ACCEPT_IMAGE_PATH(
                            base
                            .. name
                        )

                    if path then
                        return path
                    end
                end
            end
        end
    end

    -- Last fallback: previously selected arbitrary path.
    if type(read_file) == "function" then
        local ok_saved, saved =
            pcall(
                read_file,
                FALLEN_AVATAR_STATE_FILE
            )

        if ok_saved
            and type(saved) == "string"
        then
            local path =
                FALLEN_AVATAR_EDITOR_ACCEPT_IMAGE_PATH(
                    saved
                )

            if path then
                return path
            end
        end
    end

    -- Legacy common names are still supported.
    local names = {
        "avatar.png",
        "avatar.jpg",
        "avatar.jpeg",
        "avatar.bmp",
        "avatar.gif",
        "avatar.tga",
        "profile.png",
        "profile.jpg",
        "pfp.png",
        "pfp.jpg",
        "image.png",
        "image.jpg",
    }

    for _, name in ipairs(names) do
        local path =
            FALLEN_AVATAR_EDITOR_ACCEPT_IMAGE_PATH(
                base
                .. name
            )

        if path then
            return path
        end
    end

    return nil
end

function FALLEN_AVATAR_EDITOR_RELOAD_PREVIEW()
    local path =
        FALLEN_AVATAR_EDITOR_FIND_FOLDER_IMAGE()

    if not path then
        A.avatar_editor_status =
            "No image found in the avatar folder"

        return false
    end

    local ok =
        FALLEN_AVATAR_EDITOR_LOAD_PATH(
            path
        )

    if ok then
        -- Like Discord: a freshly selected image starts centered at 1x.
        S.avatar_crop_zoom = 1
        S.avatar_crop_pan_x = 0
        S.avatar_crop_pan_y = 0

        A.avatar_editor_status =
            "Loaded: "
            .. FALLEN_AVATAR_EDITOR_FILENAME(
                path
            )
    end

    return ok
end

function FALLEN_AVATAR_EDITOR_COPY_FOLDER_PATH()
    local path =
        FALLEN_AVATAR_EDITOR_FOLDER()

    if type(set_clipboard) == "function" then
        local ok =
            pcall(
                set_clipboard,
                path
            )

        if ok then
            A.avatar_editor_status =
                "Folder path copied to clipboard"

            return true
        end
    end

    A.avatar_editor_status =
        path

    return false
end

function FALLEN_AVATAR_EDITOR_OPEN_FOLDER()
    local path =
        FALLEN_AVATAR_EDITOR_FOLDER()

    local opened = false

    -- Probe common host APIs without depending on one specific Blueberry build.
    if Windows then
        if not opened
            and type(Windows.OpenFolder) == "function"
        then
            local ok =
                pcall(
                    Windows.OpenFolder,
                    Windows,
                    path
                )

            if not ok then
                ok =
                    pcall(
                        Windows.OpenFolder,
                        path
                    )
            end

            opened = ok == true
        end

        if not opened
            and type(Windows.OpenPath) == "function"
        then
            local ok =
                pcall(
                    Windows.OpenPath,
                    Windows,
                    path
                )

            if not ok then
                ok =
                    pcall(
                        Windows.OpenPath,
                        path
                    )
            end

            opened = ok == true
        end

        if not opened
            and type(Windows.ShellExecute) == "function"
        then
            local ok =
                pcall(
                    Windows.ShellExecute,
                    Windows,
                    "open",
                    path
                )

            if not ok then
                ok =
                    pcall(
                        Windows.ShellExecute,
                        Windows,
                        path
                    )
            end

            if not ok then
                ok =
                    pcall(
                        Windows.ShellExecute,
                        path
                    )
            end

            opened = ok == true
        end
    end

    if not opened
        and type(open_folder) == "function"
    then
        opened =
            pcall(
                open_folder,
                path
            )
    end

    if not opened
        and type(open_path) == "function"
    then
        opened =
            pcall(
                open_path,
                path
            )
    end

    if not opened
        and type(shell_execute) == "function"
    then
        local ok =
            pcall(
                shell_execute,
                "open",
                path
            )

        if not ok then
            ok =
                pcall(
                    shell_execute,
                    path
                )
        end

        opened = ok == true
    end

    if not opened
        and os
        and type(os.execute) == "function"
    then
        local command =
            'explorer.exe "'
            .. path
            .. '"'

        local ok =
            pcall(
                os.execute,
                command
            )

        opened = ok == true
    end

    if opened then
        A.avatar_editor_status =
            "Avatar folder opened"

        return true
    end

    -- Last fallback: make the exact folder path easy to use.
    FALLEN_AVATAR_EDITOR_COPY_FOLDER_PATH()

    return false
end

function FALLEN_AVATAR_DRAW_CROP_VIEW(
    handle,
    x,
    y,
    size,
    zoom,
    pan_x,
    pan_y,
    mask_color,
    circle_clip
)
    if not handle
        or type(DrawImage) ~= "function"
    then
        return false
    end

    local ready = true

    if type(IsImageReady) == "function" then
        local ok_ready, is_ready =
            pcall(
                IsImageReady,
                handle
            )

        ready =
            ok_ready
            and is_ready == true
    end

    if not ready then
        return false
    end

    zoom =
        clamp(
            tonumber(zoom) or 1,
            1,
            5.0
        )

    pan_x =
        clamp(
            tonumber(pan_x) or 0,
            -1,
            1
        )

    pan_y =
        clamp(
            tonumber(pan_y) or 0,
            -1,
            1
        )

    -- DrawImage supports an optional UV rectangle after the rounding value:
    -- handle,x,y,w,h,r,g,b,a,rounding,u0,v0,u1,v1
    --
    -- Crop the texture itself instead of drawing a giant moving image.
    -- Because destination x/y/w/h NEVER change, pixels physically cannot
    -- escape the preview/avatar rectangle.
    local span =
        1.0 / zoom

    local travel =
        1.0 - span

    -- Positive pan means the image itself was dragged right/down,
    -- so the source window moves left/up.
    local u0 =
        travel * 0.5
        - pan_x * travel * 0.5

    local v0 =
        travel * 0.5
        - pan_y * travel * 0.5

    u0 =
        clamp(
            u0,
            0,
            1 - span
        )

    v0 =
        clamp(
            v0,
            0,
            1 - span
        )

    local u1 =
        u0 + span

    local v1 =
        v0 + span

    local rounding =
        circle_clip
        and FALLEN_UI_LEN(size * 0.5)
        or 0

    local ok_draw =
        pcall(
            DrawImage,
            handle,
            FALLEN_UI_X(x),
            FALLEN_UI_Y(y),
            FALLEN_UI_LEN(size),
            FALLEN_UI_LEN(size),
            1,
            1,
            1,
            MENU_RENDER_ALPHA,
            rounding,
            u0,
            v0,
            u1,
            v1
        )

    if ok_draw then
        return true
    end

    -- Compatibility fallback for an older DrawImage build.
    -- It stays safely inside the viewport; zoom requires UV support.
    return
        pcall(
            DrawImage,
            handle,
            FALLEN_UI_X(x),
            FALLEN_UI_Y(y),
            FALLEN_UI_LEN(size),
            FALLEN_UI_LEN(size),
            1,
            1,
            1,
            MENU_RENDER_ALPHA,
            rounding
        ) == true
end

function FALLEN_AVATAR_EDITOR_SOURCE_PATH()
    if A.avatar_editor_candidate_path
        and not string.find(
            string.lower(A.avatar_editor_candidate_path),
            "avatar_saved_circle.png",
            1,
            true
        )
    then
        return A.avatar_editor_candidate_path
    end

    local base =
        FALLEN_AVATAR_EDITOR_FOLDER()

    if type(read_file) == "function" then
        for _, selection_file in ipairs({
            FALLEN_AVATAR_STATE_FILE,
            base .. "SELECTED_SOURCE.txt", -- legacy read-only
        }) do
        local ok, raw =
            pcall(
                read_file,
                selection_file
            )

        if ok
            and type(raw) == "string"
        then
            local path =
                FALLEN_AVATAR_EDITOR_CLEAN_PATH(
                    raw
                )

            if path
                and FALLEN_AVATAR_EDITOR_PATH_SUPPORTED(path)
            then
                if type(exists_file) ~= "function" then
                    return path
                end

                local ok_exists, exists =
                    pcall(
                        exists_file,
                        path
                    )

                if ok_exists
                    and exists == true
                then
                    if selection_file ~= FALLEN_AVATAR_STATE_FILE
                        and type(write_file) == "function"
                    then
                        pcall(write_file, FALLEN_AVATAR_STATE_FILE, path)
                    end
                    return path
                end
            end
        end
        end
    end

    local path =
        FALLEN_AVATAR_EDITOR_FIND_FOLDER_IMAGE()

    return path
end

function FALLEN_AVATAR_EDITOR_LOAD_ORIGINAL_SOURCE()
    local path =
        FALLEN_AVATAR_EDITOR_SOURCE_PATH()

    if not path then
        return false
    end

    return
        FALLEN_AVATAR_EDITOR_LOAD_PATH(
            path
        )
end

function FALLEN_AVATAR_EDITOR_OPEN()
    A.avatar_editor_open = true

    A.avatar_editor_original_zoom =
        tonumber(S.avatar_crop_zoom)
        or 1

    A.avatar_editor_original_pan_x =
        tonumber(S.avatar_crop_pan_x)
        or 0

    A.avatar_editor_original_pan_y =
        tonumber(S.avatar_crop_pan_y)
        or 0

    A.avatar_editor_status =
        "Drag image to position it. Use Zoom below."

    FALLEN_AVATAR_EDITOR_UNLOAD_CANDIDATE()
    FALLEN_AVATAR_EDITOR_LOAD_ORIGINAL_SOURCE()

    A.avatar_editor_dragging = false
    A.active_slider = nil
    numeric_stop(true)
    FALLEN_COLOR_INPUT_STOP(true)

    A.config_open = false
    A.menu_settings_open = false
    A.world_color_picker_open = false
    A.world_color_picker_drag = nil
end

function FALLEN_AVATAR_EDITOR_CANCEL()
    FALLEN_AVATAR_EDITOR_UNLOAD_CANDIDATE()

    S.avatar_crop_zoom =
        A.avatar_editor_original_zoom
        or 1

    S.avatar_crop_pan_x =
        A.avatar_editor_original_pan_x
        or 0

    S.avatar_crop_pan_y =
        A.avatar_editor_original_pan_y
        or 0

    A.avatar_editor_dragging = false
    A.avatar_editor_open = false
    A.avatar_editor_status = ""
    A.active_slider = nil
end

function FALLEN_AVATAR_EDITOR_SAVE()
    local source =
        FALLEN_AVATAR_EDITOR_SOURCE_PATH()

    if not source then
        A.avatar_editor_status =
            "No source image loaded"
        return
    end

    local handle =
        A.avatar_editor_candidate_handle

    if not handle then
        pcall(function()
            if Drawing
                and type(Drawing.LoadImageFromFile) == "function"
            then
                handle =
                    Drawing.LoadImageFromFile(
                        source
                    )
            elseif type(LoadImage) == "function" then
                handle =
                    LoadImage(
                        source
                    )
            end
        end)
    end

    if not handle then
        A.avatar_editor_status =
            "Could not load avatar"
        return
    end

    -- Candidate becomes the live image. Do NOT unload it.
    A.avatar_editor_candidate_handle = nil
    A.avatar_editor_candidate_path = nil

    _G.FALLEN_CUSTOM_AVATAR.handle =
        handle

    _G.FALLEN_CUSTOM_AVATAR.path =
        source

    _G.FALLEN_CUSTOM_AVATAR.tried =
        true

    PROFILE.avatar =
        handle

    PROFILE.avatar_done = true
    PROFILE.avatar_failed = false
    PROFILE.avatar_started = true

    -- Persist the source outside avatar; zoom/pan use the normal config.
    if type(write_file) == "function" then
        pcall(write_file, FALLEN_AVATAR_STATE_FILE, source)
    end

    A.avatar_editor_dragging = false
    A.avatar_editor_open = false
    A.avatar_editor_status = ""
    A.active_slider = nil
end

function FALLEN_AVATAR_EDITOR_FOOTER_CLICK(
    mx,
    my,
    clicked,
    x,
    y,
    size
)
    if not clicked
        or A.avatar_editor_open
        or A.world_color_picker_open
    then
        return false
    end

    if hover(
        mx,
        my,
        x,
        y,
        size,
        size
    ) then
        FALLEN_AVATAR_EDITOR_OPEN()
        return true
    end

    return false
end

function FALLEN_DRAW_AVATAR_EDITOR(
    mx,
    my,
    clicked,
    lmb,
    wx,
    wy,
    win_w,
    win_h
)
    if not A.avatar_editor_open then
        return
    end

    local pw = 468
    local ph = 396

    local px =
        wx
        + (win_w - pw) * 0.5

    local py =
        wy
        + (win_h - ph) * 0.5

    local panel_color =
        C.group_box_bg

    rounded_fill(
        wx + 4,
        wy + 4,
        win_w - 8,
        win_h - 8,
        14,
        { 0, 0, 0, 0.56 }
    )

    FALLEN_POPUP_GLOW(
        px,
        py,
        pw,
        ph,
        12,
        1
    )

    rounded_fill(
        px,
        py,
        pw,
        ph,
        12,
        panel_color
    )

    text(
        px + 16,
        py + 15,
        "Edit Avatar",
        C.text
    )

    line(
        px + 14,
        py + 39,
        px + pw - 14,
        py + 39,
        C.divider,
        1
    )

    local preview_size = 204
    local preview_x =
        px + (pw - preview_size) * 0.5

    local preview_y =
        py + 55

    rounded_fill(
        preview_x - 2,
        preview_y - 2,
        preview_size + 4,
        preview_size + 4,
        7,
        { 0.12, 0.13, 0.16, 1 }
    )

    fill(
        preview_x,
        preview_y,
        preview_size,
        preview_size,
        { 0.035, 0.038, 0.047, 1 }
    )

    circle_fill(
        preview_x + preview_size * 0.5,
        preview_y + preview_size * 0.5,
        preview_size * 0.385,
        { 0.035, 0.038, 0.047, 1 }
    )

    local preview_handle =
        A.avatar_editor_candidate_handle
        or PROFILE.avatar

    -- Use a dedicated circular destination. The source crop happens in UV
    -- space, so there is no moving square behind the circle.
    local crop_size =
        preview_size * 0.77

    local crop_x =
        preview_x
        + (preview_size - crop_size) * 0.5

    local crop_y =
        preview_y
        + (preview_size - crop_size) * 0.5

    local preview_ok =
        FALLEN_AVATAR_DRAW_CROP_VIEW(
            preview_handle,
            crop_x,
            crop_y,
            crop_size,
            S.avatar_crop_zoom,
            S.avatar_crop_pan_x,
            S.avatar_crop_pan_y,
            panel_color,
            true
        )

    if not preview_ok then
        centered_text(
            preview_x + preview_size * 0.5,
            preview_y + preview_size * 0.5 - 5,
            "No image",
            C.text_dim
        )
    end

    circle(
        preview_x + preview_size * 0.5,
        preview_y + preview_size * 0.5,
        crop_size * 0.5,
        { 0.94, 0.95, 0.98, 0.98 },
        2
    )

    local preview_hot =
        hover(
            mx,
            my,
            crop_x,
            crop_y,
            crop_size,
            crop_size
        )

    if clicked
        and preview_hot
        and preview_ok
    then
        A.avatar_editor_dragging = true

        A.avatar_editor_drag_start_mx = mx
        A.avatar_editor_drag_start_my = my

        A.avatar_editor_drag_start_pan_x =
            tonumber(S.avatar_crop_pan_x)
            or 0

        A.avatar_editor_drag_start_pan_y =
            tonumber(S.avatar_crop_pan_y)
            or 0

        A.active_slider = nil
    end

    if A.avatar_editor_dragging then
        if lmb then
            local logical_dx =
                (
                    mx
                    - (A.avatar_editor_drag_start_mx or mx)
                )
                / math.max(
                    MENU_UI_SCALE or 1,
                    0.001
                )

            local logical_dy =
                (
                    my
                    - (A.avatar_editor_drag_start_my or my)
                )
                / math.max(
                    MENU_UI_SCALE or 1,
                    0.001
                )

            local zoom =
                clamp(
                    tonumber(S.avatar_crop_zoom) or 1,
                    1,
                    5.0
                )

            local max_off =
                math.max(
                    1,
                    crop_size
                    * (zoom - 1)
                    * 0.5
                )

            S.avatar_crop_pan_x =
                clamp(
                    (A.avatar_editor_drag_start_pan_x or 0)
                    + logical_dx / max_off,
                    -1,
                    1
                )

            S.avatar_crop_pan_y =
                clamp(
                    (A.avatar_editor_drag_start_pan_y or 0)
                    + logical_dy / max_off,
                    -1,
                    1
                )
        else
            A.avatar_editor_dragging = false
        end
    end

    text(
        px + 18,
        py + 269,
        "Drag the image to reposition it",
        C.text_faint
    )

    slider_row(
        mx,
        my,
        clicked
            and not A.avatar_editor_dragging,
        lmb,
        px + 8,
        py + 283,
        pw - 16,
        "Zoom",
        "avatar_crop_zoom",
        1.00,
        5.00,
        "float"
    )

    local open_x = px + 16
    local open_y = py + 331
    local open_w = 128
    local button_h = 31

    local reload_x = open_x + open_w + 8
    local reload_w = 128

    local open_hot =
        hover(
            mx,
            my,
            open_x,
            open_y,
            open_w,
            button_h
        )

    rounded_fill(
        open_x,
        open_y,
        open_w,
        button_h,
        7,
        open_hot
            and C.card_hover
            or C.card
    )

    centered_text(
        open_x + open_w * 0.5,
        open_y + 9,
        "Open Folder",
        open_hot
            and C.text
            or C.text_dim
    )

    if clicked
        and open_hot
    then
        FALLEN_AVATAR_EDITOR_OPEN_FOLDER()
    end

    local reload_hot =
        hover(
            mx,
            my,
            reload_x,
            open_y,
            reload_w,
            button_h
        )

    rounded_fill(
        reload_x,
        open_y,
        reload_w,
        button_h,
        7,
        reload_hot
            and C.card_hover
            or C.card
    )

    centered_text(
        reload_x + reload_w * 0.5,
        open_y + 9,
        "Reload Image",
        reload_hot
            and C.text
            or C.text_dim
    )

    if clicked
        and reload_hot
    then
        FALLEN_AVATAR_EDITOR_RELOAD_PREVIEW()
    end

    local cancel_w = 76
    local save_w = 76
    local save_x =
        px + pw - 16 - save_w

    local cancel_x =
        save_x - 8 - cancel_w

    local cancel_hot =
        hover(
            mx,
            my,
            cancel_x,
            open_y,
            cancel_w,
            button_h
        )

    rounded_fill(
        cancel_x,
        open_y,
        cancel_w,
        button_h,
        7,
        cancel_hot
            and C.card_hover
            or C.card
    )

    centered_text(
        cancel_x + cancel_w * 0.5,
        open_y + 9,
        "Cancel",
        cancel_hot
            and C.text
            or C.text_dim
    )

    local save_hot =
        hover(
            mx,
            my,
            save_x,
            open_y,
            save_w,
            button_h
        )

    rounded_fill(
        save_x,
        open_y,
        save_w,
        button_h,
        7,
        save_hot
            and C.selected
            or {
                C.accent[1],
                C.accent[2],
                C.accent[3],
                0.72,
            }
    )

    centered_text(
        save_x + save_w * 0.5,
        open_y + 9,
        "Save",
        C.text
    )

    if clicked
        and cancel_hot
    then
        FALLEN_AVATAR_EDITOR_CANCEL()
        return
    end

    if clicked
        and save_hot
    then
        FALLEN_AVATAR_EDITOR_SAVE()
        return
    end

    local status =
        tostring(
            A.avatar_editor_status
            or ""
        )

    if #status > 58 then
        status =
            string.sub(
                status,
                1,
                55
            )
            .. "..."
    end

    text(
        px + 18,
        py + ph - 19,
        status,
        C.text_faint
    )
end

-- =========================================================
-- Neverlose-source top subtabs
-- =========================================================

-- Local geometry is only a fallback while remote PNGs are missing/failed.
-- Actual user-supplied images take priority when ready.
local function FALLEN_NL_FALLBACK_ICON(kind, cx, cy)
    local c = C.accent
    if kind == "rage" then
        circle(cx, cy, 6.3, c, 1.35)
        circle(cx, cy, 2.3, c, 1.15)
        line(cx - 9, cy, cx - 5.5, cy, c, 1.2)
        line(cx + 5.5, cy, cx + 9, cy, c, 1.2)
        line(cx, cy - 9, cx, cy - 5.5, c, 1.2)
        line(cx, cy + 5.5, cx, cy + 9, c, 1.2)
    elseif kind == "silent" then
        line(cx + 1, cy - 8, cx - 4, cy + 0, c, 1.5)
        line(cx - 4, cy + 0, cx + 1, cy + 0, c, 1.5)
        line(cx + 1, cy + 0, cx - 1, cy + 8, c, 1.5)
        line(cx - 1, cy + 8, cx + 6, cy - 2, c, 1.5)
        line(cx + 6, cy - 2, cx + 1, cy - 2, c, 1.5)
    elseif kind == "players" then
        circle(cx - 3.5, cy - 4, 2.7, c, 1.4)
        circle(cx + 4.0, cy - 3, 2.3, c, 1.3)
        line(cx - 9, cy + 5, cx - 7, cy + 1, c, 1.3)
        line(cx - 7, cy + 1, cx + 0, cy + 1, c, 1.3)
        line(cx + 0, cy + 1, cx + 2, cy + 6, c, 1.3)
        line(cx + 3, cy + 1, cx + 7, cy + 1, c, 1.3)
        line(cx + 7, cy + 1, cx + 9, cy + 5, c, 1.3)
    elseif kind == "world" then
        circle(cx, cy, 7.6, c, 1.35)
        line(cx - 7, cy, cx + 7, cy, c, 1.1)
        line(cx, cy - 7, cx, cy + 7, c, 1.1)
        circle(cx, cy, 4.2, c, 1.0)
    elseif kind == "armor" then
        line(cx, cy - 8, cx + 7, cy - 5, c, 1.35)
        line(cx + 7, cy - 5, cx + 6, cy + 3, c, 1.35)
        line(cx + 6, cy + 3, cx, cy + 8, c, 1.35)
        line(cx, cy + 8, cx - 6, cy + 3, c, 1.35)
        line(cx - 6, cy + 3, cx - 7, cy - 5, c, 1.35)
        line(cx - 7, cy - 5, cx, cy - 8, c, 1.35)
    elseif kind == "main" then
        for j = 1, 3 do
            local yy = cy - 5 + (j - 1) * 5
            line(cx - 8, yy, cx + 8, yy, c, 1.1)
            circle_fill(cx + (j == 2 and 3 or -3), yy, 2, C.text)
        end
    else
        circle(cx, cy, 5, c, 1.25)
    end
end

-- Neverlose-source vertical navigation: original 30px animated tabs,
-- section labels and top Save control. Individual Fallen features keep their
-- existing Lua runtimes and state; only their navigation was remapped.
local function FALLEN_NL_NAV_ITEM(mx, my, clicked, x, y, key, label, selected, action)
    local hot = hover(mx, my, x, y, 150, 30)
    A.sidebar_tab_anim[key] = lerp(
        A.sidebar_tab_anim[key] or (selected and 1 or 0),
        selected and 1 or 0, 0.05)
    local a = clamp(A.sidebar_tab_anim[key], 0, 1)
    if a > 0.002 then
        rounded_fill(x, y, 150, 30, 5,
            alpha(C.frame_active, 0.5 * a))
    end
    -- Use Fallen's existing accent-tinted icon PNGs where possible.
    -- Font Awesome glyphs from the C++ source are not exposed by Drawing.
    local icon_handle = nil
    if key == "rage" then
        icon_handle = FALLEN_AIMBOT_TAB_ICON_GET()
    elseif key == "silent" then
        icon_handle = FALLEN_SILENT_TAB_ICON_GET()
    elseif key == "players" then
        icon_handle = FALLEN_VISUALS_TAB_ICON_GET()
    elseif key == "world" then
        icon_handle = FALLEN_WORLD_TAB_ICON_GET()
    elseif key == "armor" then
        icon_handle = FALLEN_ARMOR_TAB_ICON_GET()
    elseif key == "main" then
        icon_handle = FALLEN_MISC_TAB_ICON_GET()
    end
    if icon_handle and type(DrawImage) == "function" then
        local sz = FALLEN_UI_LEN(17)
        local cx = FALLEN_UI_X(x + 19)
        local cy = FALLEN_UI_Y(y + 15)
        pcall(DrawImage, icon_handle,
            cx - sz * 0.5, cy - sz * 0.5, sz, sz,
            C.accent[1], C.accent[2], C.accent[3],
            MENU_RENDER_ALPHA, 0)
    else
        FALLEN_NL_FALLBACK_ICON(key, x + 19, y + 15)
    end
    text(x + 35, y + 8, label, C.text)
    if clicked and hot and type(action) == "function" then
        action()
    end
end

local function FALLEN_NL_NAV_SELECT(tab, visuals)
    A.config_open = false
    A.config_anim = 0
    FALLEN_CONFIGS.input_focus(false)
    if S.tab == tab and
        (visuals == nil or tonumber(S.visuals_subtab) == visuals) then
        return
    end
    S.tab = tab
    if visuals ~= nil then S.visuals_subtab = visuals end
    S.anim = 0
    A.aim_settings_open = false
    A.aim_part_dropdown_open = false
    A.silent_part_dropdown_open = false
    A.fov_settings_open = false
    A.silent_fov_settings_open = false
    A.damage_numbers_settings_open = false
    A.fov_picker_open = false
    A.world_settings_open = false
    A.world_color_picker_open = false
    A.world_color_picker_drag = nil
    A.base_box_settings_open = false
    A.menu_settings_open = false
    FALLEN_COLOR_INPUT_STOP(true)
    numeric_stop(true)
    aim_bind_cancel()
    FALLEN_SILENT_BIND_CANCEL()
end

-- =========================================================
-- Neverlose-inspired function finder (native Drawing UI).
-- Search mirrors the exact same S keys as the original function switches.
-- =========================================================
local FALLEN_SEARCH_ITEMS = {
    { "Recoil Control", "rcs_enabled", "Recoil Control" },
    { "Sideways Control", "rcs_sideways", "Recoil Control" },
    { "Silent Aim", "silent_enabled", "Silent Aim" },
    { "Team Check", "silent_team_check", "Silent Aim" },
    { "Silent Sticky Aim", "silent_sticky_aim", "Silent Aim" },
    { "Magic Bullet", "silent_magic_bullet", "Silent Aim" },
    { "Silent FOV", "silent_fov_enabled", "Silent Aim" },
    { "Silent FOV Glow", "silent_fov_glow_enabled", "Silent Aim" },
    { "Silent Filled FOV", "silent_fov_filled", "Silent Aim" },
    { "World ESP", "world_esp_enabled", "World" },
    { "Node ESP", "world_node_esp_enabled", "World" },
    { "Plant ESP", "world_plant_esp_enabled", "World" },
    { "Base ESP", "world_base_esp_enabled", "World" },
    { "Dropped Items", "world_dropped_esp_enabled", "World" },
    { "Body Bag ESP", "world_body_bag_esp_enabled", "World" },
    { "Visual Grenade", "world_grenade_esp_enabled", "World" },
    { "Show Names", "world_show_names", "World" },
    { "Show Distance", "world_show_distance", "World" },
    { "Show Icons", "world_show_icons", "World" },
    { "Fade by Distance", "world_fade_distance", "World" },
    { "Icon Glow", "world_icon_glow_enabled", "World" },
    { "Armor ESP", "armor_esp_enabled", "Armor" },
    { "Show Weapon", "armor_show_weapon", "Armor" },
    { "Armor Glow", "armor_glow_enabled", "Armor" },
    { "Armor Background", "armor_onplayer_background", "Armor" },
    { "Armor Glass", "armor_onplayer_glass", "Armor" },
    { "Bullet Tracers", "bullet_tracer_enabled", "Visuals" },
    { "Image Tracer Test x5", "bullet_tracer_image_test_enabled", "Visuals" },
    { "Hit Effects", "hit_effect_enabled", "Visuals" },
    { "FPS", "misc_fps_enabled", "Main" },
    { "Snow", "menu_snow", "Menu settings" },
    { "Rain", "menu_rain", "Menu settings" },
    { "Lightning", "menu_lightning", "Menu settings" },
    { "Dark Background", "menu_dark_background", "Menu settings" },
    { "Hotkeys", "keybinds_list_enabled", "Menu settings" },
}

local function fallen_search_close()
    A.search_open = false
    A.search_prev_keys = {}
    A.search_results_anim = 0
end

local function fallen_search_open()
    A.search_open = true
    A.search_query = ""
    A.search_last_query = ""
    A.search_results_anim = 0
    A.search_prev_keys = {}
    numeric_stop(true)
    aim_bind_cancel()
    FALLEN_SILENT_BIND_CANCEL()
    FALLEN_CONFIGS.input_focus(false)
    FALLEN_COLOR_INPUT_STOP(true)
    A.config_open = false
    A.config_anim = 0
    A.menu_settings_open = false
    A.menu_settings_anim = 0
    A.fov_picker_open = false
    A.aim_settings_open = false
    A.fov_settings_open = false
    A.silent_fov_settings_open = false
    A.world_settings_open = false
    A.armor_settings_open = false
    A.world_color_picker_open = false
    A.world_color_picker_anim = 0
    A.base_box_settings_open = false
    A.aim_part_dropdown_open = false
    A.silent_part_dropdown_open = false
    A.menu_scale_dropdown_open = false
    A.active_slider = nil
    A.menu_dragging = false
end

local function fallen_search_edge(vk)
    local held = key_down(vk)
    local prev = A.search_prev_keys[vk] == true
    A.search_prev_keys[vk] = held
    return held and not prev
end

local function fallen_search_poll()
    if not A.search_open then return end
    if fallen_search_edge(0x1B) then
        fallen_search_close()
        return
    end
    if fallen_search_edge(0x08) then
        A.search_query = string.sub(A.search_query, 1, math.max(0, #A.search_query - 1))
        return
    end
    local ctrl = key_down(0x11) or key_down(0xA2) or key_down(0xA3)
    if ctrl and fallen_search_edge(0x56) then
        if type(get_clipboard) == "function" then
            local ok, value = pcall(get_clipboard)
            if ok and type(value) == "string" then
                local plain = value:gsub("[^%w%s]", "")
                A.search_query = (A.search_query .. plain):sub(1, 27)
            end
        end
        return
    end
    if ctrl then return end
    -- Only physical keys documented by this API; edge detection avoids repeats.
    if #(A.search_query or "") >= 27 then return end
    for vk = 0x41, 0x5A do
        if fallen_search_edge(vk) then
            A.search_query = A.search_query .. string.lower(string.char(vk))
            return
        end
    end
    for number = 0, 9 do
        if fallen_search_edge(0x30 + number) or fallen_search_edge(0x60 + number) then
            A.search_query = A.search_query .. tostring(number)
            return
        end
    end
    if fallen_search_edge(0x20) then
        A.search_query = A.search_query .. " "
    end
end

local function fallen_search_normalize(q)
    return tostring(q or ""):lower():gsub("[^%w]", "")
end

local function fallen_search_draw_icon(x, y)
    local icon = FALLEN_SEARCH_ICON_GET()
    if icon and type(DrawImage) == "function" then
        pcall(DrawImage, icon,
            FALLEN_UI_X(x), FALLEN_UI_Y(y),
            FALLEN_UI_LEN(17), FALLEN_UI_LEN(17),
            1, 1, 1, MENU_RENDER_ALPHA, 0)
    else
        -- Native fallback while a remotely hosted PNG is unavailable.
        circle(x + 7, y + 7, 5, C.text_dim, 1.4)
        line(x + 11, y + 11, x + 16, y + 16, C.text_dim, 1.4)
    end
end

-- Collapsed search is only a magnifier. When opened, its field grows left,
-- so the magnifier glides left while the field's right edge stays anchored.
local function fallen_search_field_rect(wx, wy)
    local expansion = clamp(A.search_field_anim or 0, 0, 1)
    local width = 31 + 167 * expansion
    return wx + WIN_W - 18 - width, wy + 18, width, 27
end

local function fallen_search_draw(wx, wy, mx, my, clicked)
    local anim = clamp(A.search_anim or 0, 0, 1)
    local head_x, head_y, head_w, head_h = fallen_search_field_rect(wx, wy)

    if anim > 0.005 then
        -- Darken only the menu. Match its rounded outer corners instead
        -- of painting a square translucent rectangle over the shell.
        rounded_fill(wx, wy, WIN_W, WIN_H, OUTER_R,
            { 0, 0, 0, 0.74 * anim })

        local w, h = 436, 294
        local px = wx + (WIN_W - w) * 0.5
        local py = wy + (WIN_H - h) * 0.5 + (1 - anim) * 12
        local prev_alpha = MENU_RENDER_ALPHA
        MENU_RENDER_ALPHA = prev_alpha * anim
        -- Black with a little transparency, one alpha-safe pass so the
        -- corners remain smooth without dark overlap artifacts.
        rounded_fill(px, py, w, h, 11,
            { 0.004, 0.004, 0.006, 0.92 })
        text(px + w - 60, py + 17, "ESC", C.text_dim)
        line(px + 16, py + 42, px + w - 16, py + 42, C.divider, 1)

        local query = fallen_search_normalize(A.search_query)
        if query ~= "" then
            local results = {}
            for _, entry in ipairs(FALLEN_SEARCH_ITEMS) do
                if S[entry[2]] ~= nil
                    and (fallen_search_normalize(entry[1]):find(query, 1, true)
                        or fallen_search_normalize(entry[3]):find(query, 1, true))
                then
                    results[#results + 1] = entry
                end
            end

            if query ~= A.search_last_query then
                A.search_results_anim = 0
                A.search_last_query = query
            end
            A.search_results_anim = lerp(A.search_results_anim or 0, 1, 0.17)
            local vis = clamp(A.search_results_anim, 0, 1)

            if #results == 0 then
                text(px + 19, py + 66, "No matching functions", C.text_dim)
            else
                local limit = math.min(#results, 5)
                for i = 1, limit do
                    local entry = results[i]
                    local key = entry[2]
                    local yy = py + 49 + (i - 1) * 44 + (1 - vis) * 8
                    local hot = hover(mx, my, px + 14, yy, w - 28, 42)
                    if hot then
                        rounded_fill(px + 14, yy, w - 28, 40, 5, C.frame_active)
                    end
                    local value = S[key] == true
                    if clicked and A.search_open and anim > 0.75 and hot then
                        value = not value
                        S[key] = value
                        if type(FALLEN_SILENT_UI_VALUE_CHANGED) == "function" then
                            FALLEN_SILENT_UI_VALUE_CHANGED(key, value)
                        end
                    end
                    -- Same 30x17 switch geometry and animated track as original menu.
                    local target = value and 1 or 0
                    local t = A.toggles[key]
                    if t == nil then t = target end
                    t = lerp(t, target, 0.11)
                    A.toggles[key] = t
                    local old_alpha = MENU_RENDER_ALPHA
                    MENU_RENDER_ALPHA = old_alpha * vis
                    text(px + 25, yy + 7, entry[1], value and C.text or C.text_dim)
                    text(px + 25, yy + 23, entry[3], C.text_faint)
                    local tx, ty = px + w - 63, yy + 12
                    draw_switch_track(tx, ty, 30, 17, C.frame_inactive, C.frame_active, t)
                    circle_fill(tx + 8 + 14 * t, ty + 8.5, 7,
                        value and C.accent or C.text_dim)
                    MENU_RENDER_ALPHA = old_alpha
                    if i < limit then
                        line(px + 23, yy + 42, px + w - 23, yy + 42, C.divider, 1)
                    end
                end
                if #results > limit then
                    text(px + 20, py + h - 19, "Keep typing to narrow results", C.text_dim)
                end
            end
        else
            A.search_last_query = ""
            A.search_results_anim = 0
        end
        MENU_RENDER_ALPHA = prev_alpha
    end

    -- The lens travels smoothly left as the inline input expands.
    -- There is deliberately no placeholder text in either state.
    local hot = hover(mx, my, head_x, head_y, head_w, head_h)
    local field_bg = A.search_open and C.frame_active
        or (hot and C.button_hovered or C.button)
    rounded_fill(head_x, head_y, head_w, head_h, 5, field_bg)
    rounded_outline(head_x, head_y, head_w, head_h, 5,
        A.search_open and C.accent_dim or C.border, 1, field_bg)
    fallen_search_draw_icon(head_x + 7, head_y + 5)
    if A.search_open and head_w > 47 then
        local q = tostring(A.search_query or "")
        local cursor = (math.floor(tick() * 2) % 2 == 0) and "|" or ""
        -- Only render characters which actually fit in the opening field.
        local visible_chars = math.max(0, math.floor((head_w - 42) / 7))
        if visible_chars > 0 then
            local shown = (q .. cursor)
            if #shown > visible_chars then
                shown = shown:sub(#shown - visible_chars + 1)
            end
            text(head_x + 32, head_y + 7, shown, C.text)
        end
    end
end

-- =========================================================
-- Render
-- =========================================================

hooks.on_render(function()
    -- Wait until the loader has fully faded away before showing the menu.
    if _G.FallenMenuReady ~= true then
        return
    end

    local rshift = key_down(VK_RSHIFT)

    if rshift
        and not prev_rshift
        and not A.aim_bind_listening
        and not A.silent_bind_listening
        and not A.config_input_focus
        and not A.color_input.focus
    then
        S.visible = not S.visible

        if not S.visible then
            numeric_stop(true)
            A.fov_picker_open = false
            A.fov_picker_drag = nil
            A.aim_settings_open = false
            A.aim_settings_anim = 0
            A.aim_part_dropdown_open = false
            A.aim_part_dropdown_anim = 0
            A.silent_part_dropdown_open = false
            A.silent_part_dropdown_anim = 0

            A.world_settings_open = false
            A.world_settings_anim = 0
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
            A.base_box_settings_open = false
            A.base_box_settings_anim = 0
            A.base_box_settings_id = nil
            A.base_scroll_dragging = false
            FALLEN_COLOR_INPUT_STOP(true)

            A.config_open = false
            A.config_anim = 0
            FALLEN_CONFIGS.input_focus(false)
            A.search_open = false
            A.search_anim = 0
            A.search_field_anim = 0
            A.search_prev_keys = {}

            A.menu_settings_open = false
            A.menu_settings_anim = 0
            A.menu_scale_dropdown_open = false
            A.menu_scale_dropdown_anim = 0
            A.menu_type_dropdown_open = false
            A.menu_type_dropdown_anim = 0


            aim_bind_cancel()
            FALLEN_SILENT_BIND_CANCEL()
            FALLEN_BIND_CONTEXT_CLOSE()
        end
    end

    prev_rshift = rshift

    A.menu_open_target =
        S.visible and 1 or 0

    -- Smooth both opening and closing.
    A.menu_open =
        lerp(
            A.menu_open,
            A.menu_open_target,
            A.menu_open_target > A.menu_open and 0.18 or 0.22
        )

    if math.abs(A.menu_open - A.menu_open_target) < 0.002 then
        A.menu_open = A.menu_open_target
    end

    MENU_RENDER_ALPHA =
        clamp(A.menu_open, 0, 1)

    -- Once the closing animation is essentially invisible, stop drawing it.
    if A.menu_open <= 0.004
        and A.menu_open_target == 0
    then
        return
    end

    -- Poll focused UI input.
    if A.search_open then
        fallen_search_poll()
    else
        numeric_poll()
        aim_bind_poll()
        FALLEN_SILENT_BIND_POLL()
        FALLEN_CONFIGS.input_poll()
        FALLEN_COLOR_INPUT_POLL()
    end

    local lmb = key_down(VK_LBUTTON)
    local clicked =
        lmb
        and not prev_lmb
        and MENU_RENDER_ALPHA > 0.88

    A.avatar_editor_frame_clicked =
        clicked

    if A.avatar_editor_open then
        clicked = false
    end

    prev_lmb = lmb

    local rmb = key_down(VK_RBUTTON)

    local rmb_clicked =
        rmb
        and not prev_rmb
        and MENU_RENDER_ALPHA > 0.88

    if A.avatar_editor_open then
        rmb_clicked = false
    end

    prev_rmb = rmb

    if not lmb then
        A.active_slider = nil
        A.menu_dragging = false
    end

    local sw, sh = screen_size()
    local mx, my = mouse_pos()

    -- Menu Scale affects the entire UI, with gentler real growth.
    local label = S.menu_scale_percent
    local menu_scale = 1.00

    if tostring(label) == "Auto" then
        menu_scale =
            math.min(
                1.00,
                math.max(
                    0.82,
                    math.min((sw - 40) / 690, (sh - 40) / 500)
                )
            )
    else
        local p = tonumber(label) or 100

        if p == 125 then
            menu_scale = 1.06
        elseif p == 150 then
            menu_scale = 1.12
        elseif p == 175 then
            menu_scale = 1.18
        elseif p == 200 then
            menu_scale = 1.24
        else
            S.menu_scale_percent = 100
            menu_scale = 1.00
        end
    end

    WIN_W = 690
    WIN_H = 500

    if A.menu_cx == nil then
        A.menu_cx = sw * 0.5
        A.menu_cy = sh * 0.5
        A.menu_target_cx = A.menu_cx
        A.menu_target_cy = A.menu_cy
    end

    local wx = A.menu_cx - (WIN_W * menu_scale) * 0.5
    local wy = A.menu_cy - (WIN_H * menu_scale) * 0.5

    MENU_UI_SCALE = menu_scale
    MENU_UI_ORIGIN_X = wx
    MENU_UI_ORIGIN_Y = wy
    MENU_UI_TRANSFORM_ACTIVE = true

    -- Grab only the thin top edge so normal controls remain clickable.
    local drag_hot =
        hover(
            mx, my,
            wx + 10,
            wy + 2,
            WIN_W - 20,
            20
        )

    if clicked
        and drag_hot
        and not A.search_open
        and not hover(mx, my, fallen_search_field_rect(wx, wy))
        and not A.world_color_picker_open
        and (A.world_color_picker_anim or 0) <= 0.02
    then
        A.menu_dragging = true
        A.menu_drag_off_x = mx - A.menu_cx
        A.menu_drag_off_y = my - A.menu_cy
    end

    if A.menu_dragging and lmb then
        local half_w = WIN_W * menu_scale * 0.5
        local half_h = WIN_H * menu_scale * 0.5

        A.menu_target_cx =
            clamp(
                mx - A.menu_drag_off_x,
                half_w + 4,
                sw - half_w - 4
            )

        A.menu_target_cy =
            clamp(
                my - A.menu_drag_off_y,
                half_h + 4,
                sh - half_h - 4
            )
    end

    -- Smooth visual follow instead of teleporting to the mouse.
    A.menu_cx = lerp(A.menu_cx, A.menu_target_cx, A.menu_dragging and 0.32 or 0.20)
    A.menu_cy = lerp(A.menu_cy, A.menu_target_cy, A.menu_dragging and 0.32 or 0.20)

    wx = A.menu_cx - (WIN_W * menu_scale) * 0.5
    wy = A.menu_cy - (WIN_H * menu_scale) * 0.5

    MENU_UI_ORIGIN_X = wx
    MENU_UI_ORIGIN_Y = wy

    -- Whole window rises gently into place on open and drops on close.
    wy =
        wy
        + (1 - MENU_RENDER_ALPHA) * 16

    -- Snap the menu root to integer pixels so the Drawing text stays crisp.
    wx = snap(wx)
    wy = snap(wy)

    S.anim = clamp(lerp(S.anim or 0, 1, 0.045), 0, 1)

    FALLEN_APPLY_STYLE_COLOR()

    local menu_base_alpha = MENU_RENDER_ALPHA

    -- Full-screen animated weather lives BEHIND the entire menu.
    -- Convert the current menu rectangle to real screen coordinates first,
    -- then the weather renderer temporarily disables the menu transform.
    local weather_menu_x =
        FALLEN_UI_X(wx)

    local weather_menu_y =
        FALLEN_UI_Y(wy)

    local weather_menu_w =
        FALLEN_UI_LEN(WIN_W)

    local weather_menu_h =
        FALLEN_UI_LEN(WIN_H)

    FALLEN_WEATHER_MENU_RECT = {
        screen_w = sw,
        screen_h = sh,
        x = weather_menu_x,
        y = weather_menu_y,
        w = weather_menu_w,
        h = weather_menu_h,
        open_alpha = MENU_RENDER_ALPHA,
    }

    -- Optional dimmed backdrop behind the menu.
    -- It darkens the game only; the menu is drawn afterwards at normal opacity.
    if S.menu_dark_background == true
        and type(DrawBoxFilled) == "function"
    then
        DrawBoxFilled(
            0,
            0,
            sw,
            sh,
            0,
            0,
            0,
            0.45 * clamp(menu_base_alpha or 1, 0, 1)
        )
    end

    -- Same glow profile as the custom Aimbot FOV.
    local glow_rgb = {1, 1, 1, 1}

    pcall(function()
        glow_rgb =
            FALLEN_GLOW_COLOR()
    end)

    local glow_strength =
        clamp(
            (tonumber(S.menu_glow_strength) or 100) / 100,
            0,
            2
        )

    if S.menu_glow_enabled == true then
        FALLEN_DRAW_FOV_STYLE_ROUNDED_GLOW(
            wx, wy, WIN_W, WIN_H, OUTER_R,
            glow_rgb, glow_strength, 34 / 3
        )
    end

    -- Base surfaces are genuinely transparent during the transition, but
    -- sidebar/content are now two DISJOINT rounded shapes. Nothing is drawn
    -- underneath them, so their corners cannot accumulate alpha.
    local menu_texture_type =
        tostring(S.menu_type or "glass"):lower()

    local is_gradient_menu =
        menu_texture_type == "gradient"
        or menu_texture_type == "blur"

    if is_gradient_menu then
        FALLEN_DRAW_MENU_DIAGONAL_GRADIENT(
            wx,
            wy,
            WIN_W,
            WIN_H,
            menu_base_alpha
        )

    else
        -- Default / Ass / Glass:
        -- REAL rounded transition between sidebar and content.
        --
        -- The content extends underneath the sidebar by OUTER_R pixels.
        -- Then the sidebar is drawn as a fully rounded panel on top.
        -- This makes the sidebar's top-right and bottom-right corners
        -- genuinely curved, with the content visible behind the curves.
        -- Source layout is a flat 170px sidebar + content split.
        rounded_left_fill(
            wx,
            wy,
            SIDEBAR_W,
            WIN_H,
            OUTER_R,
            C.sidebar
        )

        rounded_right_fill(
            wx + SIDEBAR_W,
            wy,
            WIN_W - SIDEBAR_W,
            WIN_H,
            OUTER_R,
            C.content
        )
    end

    -- Source header strip: 170px sidebar + 60px topbar.
    -- Blur from the C++ source is intentionally omitted.
    rounded_fill(
        wx + SIDEBAR_W,
        wy,
        WIN_W - SIDEBAR_W,
        60,
        OUTER_R,
        { 0.008, 0.008, 0.008, 0.95 }
    )

    -- Cover the lower rounded corners so the topbar meets content with a flat edge.
    fill(
        wx + SIDEBAR_W,
        wy + 52,
        WIN_W - SIDEBAR_W,
        8,
        { 0.008, 0.008, 0.008, 0.95 }
    )

    -- Let the base become mostly visible before layered controls/cards fade in.
    -- This keeps the transparency animation, while preventing stacked
    -- translucent widgets from creating dark patches all over the menu.
    local detail_alpha =
        smooth01(
            (menu_base_alpha - 0.68) / 0.32
        )

    MENU_RENDER_ALPHA = detail_alpha

    if detail_alpha <= 0.002 then
        MENU_UI_TRANSFORM_ACTIVE = false
        return
    end

    -- Glass keeps its subtle original separator.
    -- Ass intentionally has NO center line: just a clean flat join.
    if menu_texture_type == "glass" then
        line(
            wx + SIDEBAR_W,
            wy + 12,
            wx + SIDEBAR_W,
            wy + WIN_H - 12,
            C.divider,
            1
        )
    end

    -- Search takes input priority over all underlying menu widgets.
    -- Keep the real click separately for controls inside the search modal.
    local search_input_click = clicked
    local search_field_hot = hover(mx, my,
        fallen_search_field_rect(wx, wy))
    if search_input_click and search_field_hot then
        if A.search_open then
            -- Clicking an active input keeps focus (Escape or outside click closes).
        else
            fallen_search_open()
        end
    end
    A.search_field_anim = exp_chase(
        tonumber(A.search_field_anim) or 0,
        A.search_open and 1 or 0,
        13,
        0.016
    )
    if math.abs(A.search_field_anim - (A.search_open and 1 or 0)) < 0.002 then
        A.search_field_anim = A.search_open and 1 or 0
    end
    A.search_anim = exp_chase(
        tonumber(A.search_anim) or 0,
        A.search_open and 1 or 0,
        16,
        0.016
    )
    if math.abs(A.search_anim - (A.search_open and 1 or 0)) < 0.001 then
        A.search_anim = A.search_open and 1 or 0
    end
    local search_blocks_menu = A.search_open or (A.search_anim or 0) > 0.02
    if search_blocks_menu then
        clicked = false
        rmb_clicked = false
        lmb = false
        A.active_slider = nil
        A.menu_dragging = false
    end

    -- Real FN PNG from the supplied URL (not text). The label on the right
    -- stays plain Drawing.DrawText as requested.
    local brand_icon_x = wx + 12
    local brand_icon_y = wy + 8
    local brand_icon_size = 40
    local brand_text_x = wx + 63
    local brand_title_y = wy + 10
    local brand_sub_y = wy + 27

    local brand_fn_handle = FALLEN_BRAND_FN_ICON_GET()
    if brand_fn_handle and type(DrawImage) == "function" then
        -- The API's rounding parameter clips the actual icon image.
        pcall(
            DrawImage,
            brand_fn_handle,
            FALLEN_UI_X(brand_icon_x),
            FALLEN_UI_Y(brand_icon_y),
            FALLEN_UI_LEN(brand_icon_size),
            FALLEN_UI_LEN(brand_icon_size),
            1, 1, 1, MENU_RENDER_ALPHA,
            FALLEN_UI_LEN(7)
        )
    else
        -- Only a loading/error fallback; actual FN image is always preferred.
        rounded_fill(brand_icon_x, brand_icon_y,
            brand_icon_size, brand_icon_size, 7,
            {0.018, 0.060, 0.14, 1})
        centered_text(brand_icon_x + brand_icon_size * 0.5,
            brand_icon_y + 13, "FN", C.text)
    end

    -- A title-case wordmark fits the compact header better than all caps.
    text(
        brand_text_x,
        brand_title_y,
        "Fallen",
        C.text
    )

    text(
        brand_text_x,
        brand_sub_y,
        "Fallen survival",
        alpha(C.text, 0.30)
    )

    -- Preserve the secret triple-click gesture on the compact brand.
    if clicked
        and hover(
            mx,
            my,
            wx + 13,
            wy + 6,
            156,
            42
        )
    then
        FALLEN_SECRET_BRAND_CLICK()
    end

    -- If the secret tab gets disabled while selected, fall back to Misc.
    if S.tab == 4
        and not (
            A.secret_unlocked
            and S.secret_enabled == true
        )
    then
        S.tab = 3
        S.anim = 0
    end

    -- Neverlose-style sidebar is the ONLY navigation for Visuals pages.
    -- Less vertical whitespace between Aimbot/Visuals; Armor is no longer
    -- hidden in a redundant top tab. Scripts was a wrong alias for Configs.
    A.visuals_expanded = false
    A.visuals_expand_anim = 0
    local nav_click = clicked
        and not A.world_color_picker_open
        and (A.world_color_picker_anim or 0) <= 0.02
        and not A.menu_settings_open
        and not A.avatar_editor_open
    local nav_x = wx + 10

    text(wx + 20, wy + 70, "Combat", C.text_faint)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 90,
        "rage", "Recoil Control", not A.config_open and S.tab == 1,
        function() FALLEN_NL_NAV_SELECT(1) end)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 123,
        "silent", "Silent Aim", not A.config_open and S.tab == 5,
        function() FALLEN_NL_NAV_SELECT(5) end)

    text(wx + 20, wy + 163, "Visuals", C.text_faint)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 183,
        "players", "Players",
        not A.config_open and S.tab == 2
            and (tonumber(S.visuals_subtab) or 0) == 0,
        function() FALLEN_NL_NAV_SELECT(2, 0) end)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 216,
        "world", "World",
        not A.config_open and S.tab == 2
            and (tonumber(S.visuals_subtab) or 0) == 1,
        function() FALLEN_NL_NAV_SELECT(2, 1) end)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 249,
        "armor", "Armor",
        not A.config_open and S.tab == 2
            and (tonumber(S.visuals_subtab) or 0) == 2,
        function() FALLEN_NL_NAV_SELECT(2, 2) end)

    text(wx + 20, wy + 293, "Miscellaneous", C.text_faint)
    FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x, wy + 313,
        "main", "Main", not A.config_open and S.tab == 3,
        function() FALLEN_NL_NAV_SELECT(3) end)

    -- Original hidden Fallen item remains hidden until its triple-click.
    if A.secret_unlocked and S.secret_enabled == true then
        FALLEN_NL_NAV_ITEM(mx, my, nav_click, nav_x,
            wy + WIN_H - 118, "secret", "Secret",
            not A.config_open and S.tab == 4,
            function() FALLEN_NL_NAV_SELECT(4) end)
    end

    -- Sidebar footer: live Roblox avatar + username.
    update_profile()

    line(wx, wy + WIN_H - 50, wx + SIDEBAR_W, wy + WIN_H - 50, C.divider, 1)

    local avatar_size = 30

    local avatar_x = wx + 15
    local avatar_y = wy + WIN_H - 40

    local avatar_drawn = false

    circle_fill(
        avatar_x + avatar_size * 0.5,
        avatar_y + avatar_size * 0.5,
        avatar_size * 0.5,
        { 0.11, 0.12, 0.14, 1 }
    )

    if PROFILE.avatar
        and type(DrawImage) == "function"
    then
        avatar_drawn =
            FALLEN_AVATAR_DRAW_CROP_VIEW(
                PROFILE.avatar,
                avatar_x,
                avatar_y,
                avatar_size,
                S.avatar_crop_zoom,
                S.avatar_crop_pan_x,
                S.avatar_crop_pan_y,
                {
                    C.sidebar[1],
                    C.sidebar[2],
                    C.sidebar[3],
                    1,
                },
                true
            )
    end

    if not avatar_drawn then
        local first = string.sub(PROFILE.name or "F", 1, 1)
        if first == "" then first = "F" end

        centered_text(
            avatar_x + avatar_size * 0.5,
            avatar_y + avatar_size * 0.5 - 6,
            string.upper(first),
            C.accent
        )
    end

    local avatar_hot =
        hover(
            mx,
            my,
            avatar_x,
            avatar_y,
            avatar_size,
            avatar_size
        )

    A.avatar_hover_anim =
        lerp(
            tonumber(A.avatar_hover_anim) or 0,
            avatar_hot and 1 or 0,
            0.24
        )

    if (A.avatar_hover_anim or 0) > 0.003 then
        -- Soft gray wash makes it obvious that the avatar is clickable.
        circle_fill(
            avatar_x + avatar_size * 0.5,
            avatar_y + avatar_size * 0.5,
            avatar_size * 0.5,
            {
                0.58,
                0.58,
                0.58,
                0.22 * (A.avatar_hover_anim or 0),
            }
        )
    end

    FALLEN_AVATAR_EDITOR_FOOTER_CLICK(
        mx,
        my,
        clicked,
        avatar_x,
        avatar_y,
        avatar_size
    )

    local username = tostring(PROFILE.name or "Roblox User")
    if #username > 14 then
        username = string.sub(username, 1, 12) .. ".."
    end

    text(wx + 50, wy + WIN_H - 40, username, C.text)
    text(wx + 50, wy + WIN_H - 25, "Till:", C.text_dim)
    text(wx + 78, wy + WIN_H - 25, "Lifetime", C.accent)

    local gear_x =
        wx + SIDEBAR_W - 17

    local gear_y =
        wy + WIN_H - 18

    local gear_hot =
        hover(
            mx,
            my,
            gear_x - 11,
            gear_y - 11,
            22,
            22
        )

    local gear_hover_anim =
        FALLEN_GEAR_HOVER_STEP(
            gear_hot
        )

    if gear_hover_anim > 0.002 then
        circle_fill(
            gear_x,
            gear_y,
            10
                + gear_hover_anim,
            {
                0.10,
                0.105,
                0.125,
                0.18
                    + 0.82
                    * gear_hover_anim,
            }
        )
    end

    FALLEN_DRAW_GEAR(
        gear_x,
        gear_y,
        gear_hot,
        gear_hover_anim
    )

    if clicked
        and gear_hot
        and not A.world_color_picker_open
        and (A.world_color_picker_anim or 0) <= 0.02
    then
        A.menu_settings_open =
            not A.menu_settings_open

        A.menu_scale_dropdown_open = false
        A.menu_type_dropdown_open = false

        if A.menu_settings_open then
            A.config_open = false
            FALLEN_CONFIGS.input_focus(false)

            A.aim_settings_open = false
            A.aim_part_dropdown_open = false
            A.fov_picker_open = false

            A.world_settings_open = false

            if A.world_color_picker_key ~= "menu_glow"
                and A.world_color_picker_key ~= "menu_gradient_a"
                and A.world_color_picker_key ~= "menu_gradient_b"
            then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            end

            numeric_stop(true)
            aim_bind_cancel()
        else
        end
    end

    -- Top source Save button; opens the integrated Configs page.
    local content_x = wx + SIDEBAR_W + 15
    local content_w = WIN_W - SIDEBAR_W - 30

    local cfg_x = wx + 190
    local cfg_y = wy + 18
    local cfg_h = 29
    -- The header is only as wide as its selected preset name. The Lua
    -- Drawing API has no text-measure function, so use glyph-based widths.
    local cfg_name = tostring(A.config_selected
        or FALLEN_CONFIGS.CONFIG.loaded_name or "")
    if #cfg_name > 35 then cfg_name = cfg_name:sub(1, 35) end
    local cfg_name_w = 0
    for i = 1, #cfg_name do
        local ch = cfg_name:sub(i, i)
        if ch == "i" or ch == "l" or ch == "I" or ch == "1" then
            cfg_name_w = cfg_name_w + 4
        elseif ch == "W" or ch == "M" or ch == "w" or ch == "m" then
            cfg_name_w = cfg_name_w + 9
        elseif ch == " " or ch == "." or ch == "_" then
            cfg_name_w = cfg_name_w + 5
        else
            cfg_name_w = cfg_name_w + 7
        end
    end
    local cfg_w = clamp(38 + cfg_name_w, 38, 390)

    local cfg_hot =
        hover(
            mx,
            my,
            cfg_x,
            cfg_y,
            cfg_w,
            cfg_h
        )

    rounded_fill(
        cfg_x,
        cfg_y,
        cfg_w,
        cfg_h,
        4,
        cfg_hot
            and C.button_hovered
            or C.button
    )

    rounded_outline(
        cfg_x,
        cfg_y,
        cfg_w,
        cfg_h,
        4,
        C.border,
        1,
        cfg_hot
            and C.button_hovered
            or C.button
    )

    local cfg_btn_bg =
        cfg_hot
            and C.button_hovered
            or C.button

    local cfg_text_col =
        cfg_hot and C.text or C.text_dim

    local save_icon_size = 14
    local save_icon_x = cfg_x + 11
    local save_icon_y = cfg_y + math.floor((cfg_h - save_icon_size) * 0.5)

    local save_icon = FALLEN_SAVE_ICON_GET()
    if save_icon and type(DrawImage) == "function" then
        pcall(
            DrawImage,
            save_icon,
            FALLEN_UI_X(save_icon_x),
            FALLEN_UI_Y(save_icon_y),
            FALLEN_UI_LEN(save_icon_size),
            FALLEN_UI_LEN(save_icon_size),
            1, 1, 1, MENU_RENDER_ALPHA, 0
        )
    end

    -- Original Save image + selected config name. No arrow or fake icon.
    text(cfg_x + 34, cfg_y + 9, cfg_name, cfg_text_col)

    if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
            clicked,
            "config_open"
        )
        and cfg_hot
        and not A.world_color_picker_open
        and (A.world_color_picker_anim or 0) <= 0.02
    then
        A.config_open =
            not A.config_open
        -- Preserve current animation amount on reversal: fade-in and fade-out
        -- now run through the same curve without jumping to zero.
        A.config_last_t = tick()
        A.config_row_menu = nil
        A.config_sort_open = false

        if A.config_open then
            numeric_stop(true)
            aim_bind_cancel()

            A.menu_settings_open = false
            A.menu_scale_dropdown_open = false
            A.menu_type_dropdown_open = false

            A.aim_settings_open = false
            A.aim_part_dropdown_open = false
            A.fov_picker_open = false

            A.world_settings_open = false
            A.world_color_picker_open = false
            A.world_color_picker_drag = nil
        else
            FALLEN_CONFIGS.input_focus(false)
        end
    end

    line(content_x, wy + 60, wx + WIN_W - 16, wy + 60, C.divider, 1)

    -- Page content.
    local page_x = content_x
    local page_y = wy + 81
    local page_w = content_w

    local slide = (1 - S.anim) * 5
    page_y = page_y - slide

    local config_overlay_open =
        A.config_open
        or (A.config_anim or 0) > 0.02

    local menu_settings_overlay_open =
        A.menu_settings_open
        or (A.menu_settings_anim or 0) > 0.02

    local any_overlay_open =
        config_overlay_open
        or menu_settings_overlay_open
        or A.world_color_picker_open == true
        or (A.world_color_picker_anim or 0) > 0.02

    local bind_context_open = A.bind_context ~= nil
        or (A.bind_popup_anim or 0) > 0.012

    local page_clicked =
        clicked
        and not any_overlay_open
        and not bind_context_open

    local page_rmb_clicked =
        rmb_clicked
        and not any_overlay_open

    MENU_RENDER_ALPHA = detail_alpha * S.anim

    if A.bind_context == "aim" and S.tab ~= 1 then
        FALLEN_BIND_CONTEXT_CLOSE()
    elseif A.bind_context == "silent" and S.tab ~= 5 then
        FALLEN_BIND_CONTEXT_CLOSE()
    end

    if S.tab == 1 then
        draw_aimbot_page(
            mx,
            my,
            page_clicked,
            lmb,
            page_rmb_clicked,
            page_x,
            page_y,
            page_w
        )
    elseif S.tab == 5 then
        FALLEN_DRAW_SILENT_AIM_PAGE(
            mx,
            my,
            page_clicked,
            lmb,
            page_rmb_clicked,
            page_x,
            page_y,
            page_w
        )
    elseif S.tab == 2 then
        local visuals_page =
            tonumber(S.visuals_subtab)
            or 0

        if visuals_page == 1 then
            -- World keeps the entire current World page.
            draw_visuals_page(
                mx,
                my,
                page_clicked,
                lmb,
                page_rmb_clicked,
                page_x,
                page_y,
                page_w
            )

        elseif visuals_page == 2 then
            FALLEN_DRAW_ARMOR_PAGE(
                mx,
                my,
                page_clicked,
                lmb,
                page_rmb_clicked,
                page_x,
                page_y,
                page_w
            )

        else
            FALLEN_DRAW_VISUALS_MAIN_PAGE(
                mx,
                my,
                page_clicked,
                lmb,
                page_rmb_clicked,
                page_x,
                page_y,
                page_w
            )
        end

    elseif S.tab == 3 then
        section_title(
            page_x,
            page_y,
            "Misc"
        )

        local misc_controls_clicked =
            page_clicked
            and not A.world_color_picker_open

        card(
            page_x,
            page_y + 25,
            page_w,
            74,
            11
        )

        toggle_row(
            mx,
            my,
            misc_controls_clicked,
            page_x,
            page_y + 32,
            page_w,
            "FPS",
            "misc_fps_enabled",
            false
        )

    elseif S.tab == 4
        and A.secret_unlocked
        and S.secret_enabled == true
    then
        section_title(
            page_x,
            page_y,
            "Secret"
        )

        card(
            page_x,
            page_y + 25,
            page_w,
            247,
            11
        )

        -- The style dropdown behaves as a modal overlay inside Secret.
        -- While it is open (or still animating closed), controls underneath
        -- are rendered normally but receive NO click input.
        local secret_style_overlay_active =
            A.secret_crosshair_style_open == true
            or (A.secret_crosshair_style_anim or 0) > 0.02

        local secret_controls_clicked =
            page_clicked
            and not secret_style_overlay_active

        toggle_row(
            mx,
            my,
            secret_controls_clicked,
            page_x,
            page_y + 32,
            page_w,
            "Crosshair",
            "secret_crosshair",
            false
        )

        slider_row(
            mx,
            my,
            secret_controls_clicked,
            lmb,
            page_x,
            page_y + 65,
            page_w,
            "Size",
            "secret_crosshair_size",
            8,
            40,
            "int"
        )

        local style_row_x = page_x
        local style_row_y = page_y + 98
        local style_row_w = page_w
        local style_hot =
            row_hover(
                mx,
                my,
                style_row_x,
                style_row_y,
                style_row_w,
                41
            )

        text(
            style_row_x + 13,
            style_row_y + 14,
            "Style",
            FALLEN_HOVER_TEXT(
                "secret_crosshair_style_label",
                style_hot,
                C.text
            )
        )

        local style_box_x = style_row_x + style_row_w - 142
        local style_box_y = style_row_y + 8
        local style_box_w = 130
        local style_box_h = 25

        rounded_fill(
            style_box_x,
            style_box_y,
            style_box_w,
            style_box_h,
            6,
            C.toggle_off
        )

        local style_box_hot =
            hover(
                mx,
                my,
                style_box_x,
                style_box_y,
                style_box_w,
                style_box_h
            )

        text(
            style_box_x + 10,
            style_box_y + 7,
            tostring(
                S.secret_crosshair_style
                    or "Sharp"
            ),
            FALLEN_HOVER_TEXT(
                "secret_crosshair_style_value",
                style_box_hot,
                C.text
            )
        )

        text(
            style_box_x + style_box_w - 17,
            style_box_y + 7,
            A.secret_crosshair_style_open
                and "^"
                or "v",
            C.text_dim
        )

        -- The selector itself can always close an already-open popup,
        -- but opening it is only allowed when no other modal is active.
        if FALLEN_DROPDOWN_TRIGGER_ALLOWED(
                clicked,
                "secret_crosshair_style_open"
            )
            and style_box_hot
            and not A.world_color_picker_open
            and (
                A.secret_crosshair_style_open
                or not secret_style_overlay_active
            )
        then
            A.secret_crosshair_style_open =
                not A.secret_crosshair_style_open

            numeric_stop(true)
            A.active_slider = nil
        end

        line(
            page_x + 12,
            page_y + 138,
            page_x + page_w - 12,
            page_y + 138,
            C.divider,
            1
        )

        local color_row_y = page_y + 139
        local color_hot =
            row_hover(
                mx,
                my,
                page_x,
                color_row_y,
                page_w,
                41
            )

        text(
            page_x + 13,
            color_row_y + 14,
            "Color",
            FALLEN_HOVER_TEXT(
                "secret_crosshair_color",
                color_hot,
                C.text
            )
        )

        local sc_swatch_w = 18
        local sc_swatch_h = 18
        local sc_swatch_x = page_x + page_w - 40
        local sc_swatch_y = color_row_y + 11

        fallen_color_swatch(sc_swatch_x, sc_swatch_y,
            sc_swatch_w, sc_swatch_h, FALLEN_SECRET_CROSSHAIR_COLOR())

        local sc_swatch_hot =
            hover(
                mx,
                my,
                sc_swatch_x,
                sc_swatch_y,
                sc_swatch_w,
                sc_swatch_h
            )

        if secret_controls_clicked
            and sc_swatch_hot
        then
            FALLEN_COLOR_INPUT_STOP(true)

            if A.world_color_picker_open
                and A.world_color_picker_key == "secret_crosshair"
            then
                A.world_color_picker_open = false
                A.world_color_picker_drag = nil
            else
                A.world_color_picker_key = "secret_crosshair"
                A.world_color_picker_open = true
                A.world_color_picker_drag = nil

                A.world_color_picker_anchor_x =
                    FALLEN_UI_X(sc_swatch_x)

                A.world_color_picker_anchor_y =
                    FALLEN_UI_Y(sc_swatch_y)

                A.world_color_picker_anchor_w =
                    FALLEN_UI_LEN(sc_swatch_w)

                A.world_color_picker_anchor_h =
                    FALLEN_UI_LEN(sc_swatch_h)
            end
        end

        toggle_row(
            mx,
            my,
            secret_controls_clicked,
            page_x,
            page_y + 172,
            page_w,
            "Rotate Animation",
            "secret_crosshair_rotate",
            false
        )

        line(
            page_x + 12,
            page_y + 213,
            page_x + page_w - 12,
            page_y + 213,
            C.divider,
            1
        )

        toggle_row(
            mx,
            my,
            secret_controls_clicked,
            page_x,
            page_y + 214,
            page_w,
            "Desync",
            "secret_desync_enabled",
            false
        )

        -- IMPORTANT: render the popup LAST so Color / Rotate / Desync controls
        -- can never visually draw over it.
        local secret_dropdown_hot =
            FALLEN_DRAW_SECRET_CROSSHAIR_STYLE_DROPDOWN(
                mx,
                my,
                clicked
                    and not A.world_color_picker_open,
                style_box_x,
                style_box_y + 30,
                style_box_w
            )

        -- Outside click only closes the dropdown. Because the controls above
        -- used secret_controls_clicked=false for this frame, that same click
        -- cannot activate anything underneath the popup.
        if clicked
            and A.secret_crosshair_style_open
            and not style_box_hot
            and not secret_dropdown_hot
            and not A.world_color_picker_open
        then
            A.secret_crosshair_style_open = false
        end
    end

    MENU_RENDER_ALPHA = detail_alpha

    -- Menu appearance popup sits above the footer and page.
    FALLEN_DRAW_MENU_SETTINGS(
        mx,
        my,
        clicked
            and not A.world_color_picker_open
            and (A.world_color_picker_anim or 0) <= 0.02,
        lmb,
        gear_x,
        gear_y
    )

    -- Presets dropdown sits ABOVE the regular page, exactly as in the video.
    -- Underlying page controls use page_clicked=false while it is open.
    if A.config_open or (A.config_anim or 0) > 0.005 then
        FALLEN_CONFIGS.draw_page(
            mx, my,
            clicked and not A.avatar_editor_open,
            lmb, wx, wy
        )
    end

    -- RMB keybind editor is drawn above all regular settings panels.
    if A.bind_context or (A.bind_popup_anim or 0) > 0.012 then
        FALLEN_DRAW_BIND_CONTEXT(mx, my, clicked)
    end

    -- TRUE MODAL COLOR PICKER.
    -- Rendered last so it is always above page/config/menu-settings.
    if A.world_color_picker_open
        or (A.world_color_picker_anim or 0) > 0.01
    then
        draw_world_color_picker(
            mx,
            my,
            clicked,
            lmb
        )
    end

    -- Search appears over every normal menu component.
    if A.search_open and search_input_click and not search_field_hot then
        local mw, mh = 436, 294
        local px = wx + (WIN_W - mw) * 0.5
        local py = wy + (WIN_H - mh) * 0.5
        -- Clicking outside the search panel closes it; result clicks stay inside.
        if not hover(mx, my, px, py, mw, mh) then
            fallen_search_close()
        end
    end
    fallen_search_draw(wx, wy, mx, my, search_input_click)

    -- Avatar editor is a true modal and renders above everything else.
    FALLEN_DRAW_AVATAR_EDITOR(
        mx,
        my,
        A.avatar_editor_frame_clicked,
        lmb,
        wx,
        wy,
        WIN_W,
        WIN_H
    )

    -- Keep helper state sane for the next frame.
    MENU_UI_TRANSFORM_ACTIVE = false
    MENU_RENDER_ALPHA = 1
end)

-- Weather is deliberately rendered in a SECOND pass after the full menu.
-- If the Drawing backend has a per-frame primitive budget, the interface
-- always gets priority. Particles are excluded from the menu rectangle, so
-- visually they still remain behind the UI.
hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    local weather_active =
        (
            S.visible == true
            and (
                S.menu_snow == true
                or S.menu_rain == true
                or S.menu_lightning == true
            )
        )
        or (A.weather_snow_alpha or 0) > 0.01
        or (A.weather_rain_alpha or 0) > 0.01
        or (A.weather_lightning_alpha or 0) > 0.01
        or (A.weather_lightning_flash or 0) > 0.01
        or (
            type(A.weather_snow_bank) == "table"
            and #A.weather_snow_bank > 0
            and (A.weather_snow_alpha or 0) > 0.005
        )

    if not weather_active then
        return
    end

    local r =
        FALLEN_WEATHER_MENU_RECT

    if not r then
        return
    end

    -- Main menu callback restores these to neutral at its end; force them
    -- neutral anyway so this pass cannot affect the next frame's menu.
    local old_transform = MENU_UI_TRANSFORM_ACTIVE
    local old_alpha = MENU_RENDER_ALPHA

    MENU_UI_TRANSFORM_ACTIVE = false
    MENU_RENDER_ALPHA = 1

    local ok, err =
        pcall(
            FALLEN_DRAW_MENU_WEATHER,
            r.screen_w,
            r.screen_h,
            r.x,
            r.y,
            r.w,
            r.h
        )

    MENU_UI_TRANSFORM_ACTIVE = old_transform
    MENU_RENDER_ALPHA = old_alpha

    if not ok
        and type(warn) == "function"
    then
        -- Do not spam every frame if an API-specific primitive fails.
        if not FALLEN_WEATHER_DRAW_WARNED then
            FALLEN_WEATHER_DRAW_WARNED = true
            pcall(
                warn,
                "[Fallen-lua weather] " .. tostring(err)
            )
        end
    end
end)


hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    if S.keybinds_list_enabled ~= true
        and (A.keybinds_panel_anim or 0) <= 0.002
    then
        return
    end

    pcall(
        FALLEN_DRAW_KEYBINDS_LIST
    )
end)


print(SYS .. "loaded | v138 | lean image cache | toggle=RIGHT SHIFT (0xA1)")


-- =========================================================
-- Loader shown before the menu
-- =========================================================

-- Fallen Survival loader
-- Adapted for the user's custom Lua API.

-- Product artwork (URL loader image)
-- Same image object is reused by both loader pages.
--
-- fotovssylku /i/... is usually an image PAGE, not raw PNG bytes.
-- Resolve its og:image/twitter:image first, then feed the direct URL
-- to Drawing.LoadImage.

_G.FALLEN_LOADER_PRODUCT_PAGE_URL =
    "https://fotovssylku.ru/i/noFilter-%281%29.cla3G"

_G.FALLEN_LOADER_PRODUCT_IMAGE_URL =
    _G.FALLEN_LOADER_PRODUCT_PAGE_URL

_G.FALLEN_LOADER_HEADER_LOGO_PAGE_URL =
    "https://fotovssylku.ru/i/%D0%91%D0%B5%D0%BB%D1%8B%D0%B9-%D0%BB%D0%BE%D0%B3%D0%BE%D1%82%D0%B8%D0%BF-FN-%D1%81-%D1%81%D0%B8%D0%BD%D0%B8%D0%BC-%D1%81%D0%B2%D0%B5%D1%87%D0%B5%D0%BD%D0%B8%D0%B5%D0%BC.1azOn"

_G.FALLEN_LOADER_HEADER_LOGO_IMAGE_URL =
    _G.FALLEN_LOADER_HEADER_LOGO_PAGE_URL

function FALLEN_LOADER_RESOLVE_IMAGE_URL(url)
    if type(url) ~= "string"
        or url == ""
    then
        return nil
    end

    local disk_cache = _G.FALLEN_IMAGE_DISK_CACHE
    if type(disk_cache) == "table" then
        local saved = disk_cache.lookup(url)
        if saved then return saved end
    end

    -- Do not repeatedly request image-sharing HTML when a direct image URL
    -- was successfully extracted earlier in this session.
    _G.FALLEN_RESOLVED_IMAGE_CACHE =
        _G.FALLEN_RESOLVED_IMAGE_CACHE or {}
    local cached = _G.FALLEN_RESOLVED_IMAGE_CACHE[url]
    if type(cached) == "string" and cached ~= "" then
        return cached
    end

    if not Http
        or type(Http.get) ~= "function"
    then
        return url
    end

    -- Never block startup or render ticks on synchronous Http.get calls;
    -- Drawing.LoadImage handles async remote fetches natively without freezing.
    return url
end

-- =========================================================
-- Startup image preloader (sequential / low-stutter)
-- Every image is requested during Lua startup, but NOT all at once.
-- One logical image is started, we wait for ready/fail (or a timeout),
-- then move to the next one. This prevents a huge LoadImage burst.
-- =========================================================

_G.FALLEN_IMAGE_PRELOAD_HANDLES =
    _G.FALLEN_IMAGE_PRELOAD_HANDLES
    or {}

_G.FALLEN_IMAGE_PRELOAD_QUEUE = {}
_G.FALLEN_IMAGE_PRELOAD_QUEUED = {}
_G.FALLEN_IMAGE_PRELOAD_STARTED = false
_G.FALLEN_IMAGE_PRELOAD_DONE = false
_G.FALLEN_IMAGE_PRELOAD_INDEX = 0
_G.FALLEN_IMAGE_PRELOAD_TOTAL = 0
_G.FALLEN_IMAGE_PRELOAD_SPECIAL_TOTAL = 0

function FALLEN_PRELOAD_QUEUE_URL(url)
    if type(url) ~= "string"
        or url == ""
    then
        return
    end

    if _G.FALLEN_IMAGE_PRELOAD_QUEUED[url] then
        return
    end

    _G.FALLEN_IMAGE_PRELOAD_QUEUED[url] = true

    table.insert(
        _G.FALLEN_IMAGE_PRELOAD_QUEUE,
        url
    )
end

-- One logical asset can have several fallback URLs. Preload one asset,
-- trying the candidates on separate frames, instead of caching just the
-- first URL. Each asset is saved once and can be reused by all aliases.
function FALLEN_PRELOAD_QUEUE_GROUP(urls, category, name)
    if type(urls) == "string" then urls = { urls } end
    if type(urls) ~= "table" then return end
    local list, seen = {}, {}
    for _, url in ipairs(urls) do
        if type(url) == "string" and url ~= "" and not seen[url] then
            list[#list + 1] = url
            seen[url] = true
        end
    end
    local primary = list[1]
    if not primary then return end
    -- Direct-image entries often list one CDN variant while the renderer
    -- already has a fallback generator; use those same alternatives in cache.
    if #list == 1 and primary:find("wikia.nocookie.net", 1, true)
        and type(FALLEN_WEAPON_MAKE_FANDOM_FALLBACKS) == "function"
    then
        local alternatives = FALLEN_WEAPON_MAKE_FANDOM_FALLBACKS(primary)
        if type(alternatives) == "table" then
            for _, url in ipairs(alternatives) do
                if type(url) == "string" and url ~= "" and not seen[url] then
                    list[#list + 1] = url
                    seen[url] = true
                end
            end
        end
    end
    local disk_cache = _G.FALLEN_IMAGE_DISK_CACHE
    if type(disk_cache) == "table" then
        disk_cache.register_group(list, category, name)
        if not disk_cache.lookup(primary) then
            local all_blocked = true
            for _, candidate in ipairs(list) do
                if not disk_cache.is_blocked(candidate) then
                    all_blocked = false
                    break
                end
            end
            if all_blocked then return end
        end
    end
    if _G.FALLEN_IMAGE_PRELOAD_QUEUED[primary] then return end
    _G.FALLEN_IMAGE_PRELOAD_QUEUED[primary] = true
    table.insert(_G.FALLEN_IMAGE_PRELOAD_QUEUE, {
        source = primary,
        urls = list,
        try_index = 1,
        category = category or "Other",
        name = name or "Image",
    })
end

function FALLEN_PRELOAD_QUEUE_ASSET_MAP(map, category)
    if type(map) ~= "table" then return end
    for name, urls in pairs(map) do
        FALLEN_PRELOAD_QUEUE_GROUP(urls, category, tostring(name))
    end
end

function FALLEN_BUILD_IMAGE_PRELOAD_QUEUE()
    _G.FALLEN_IMAGE_PRELOAD_QUEUE = {}
    _G.FALLEN_IMAGE_PRELOAD_QUEUED = {}

    -- Grenade URLs are alternatives for ONE icon.
    FALLEN_PRELOAD_QUEUE_GROUP(FALLEN_GRENADE_ICON_URLS, "Grenades", "Grenade")
    -- These maps contain all known Armor and Dropped Item/weapon icons.
    FALLEN_PRELOAD_QUEUE_ASSET_MAP(FALLEN_ARMOR_ICON_URLS, "Armor ESP")
    FALLEN_PRELOAD_QUEUE_ASSET_MAP(FALLEN_WEAPON_ICON_URLS, "Dropped Items")
    FALLEN_PRELOAD_QUEUE_ASSET_MAP(FALLEN_WEAPON_DIRECT_ICON_URLS, "Dropped Items")
    FALLEN_PRELOAD_QUEUE_ASSET_MAP(FALLEN_KEYCARD_ICON_URLS, "Keycards")

    if type(WORLD_UI_ITEMS) == "table" then
        for _, cfg in ipairs(WORLD_UI_ITEMS) do
            if cfg and type(cfg.direct_urls) == "table" then
                FALLEN_PRELOAD_QUEUE_GROUP(cfg.direct_urls, "World ESP", tostring(cfg.name or cfg.label or "World icon"))
            end
        end
    end
end

function FALLEN_PRELOAD_FINISH_ONE()
    _G.FALLEN_IMAGE_PRELOAD_INDEX =
        (tonumber(_G.FALLEN_IMAGE_PRELOAD_INDEX) or 0)
        + 1
end

function FALLEN_BEGIN_IMAGE_PRELOAD()
    if _G.FALLEN_IMAGE_PRELOAD_STARTED == true then
        return
    end

    FALLEN_BUILD_IMAGE_PRELOAD_QUEUE()

    _G.FALLEN_IMAGE_PRELOAD_SPECIALS = {
        FALLEN_GRENADE_ICON_GET,
        FALLEN_BRAND_FN_ICON_GET,
        FALLEN_SAVE_ICON_GET,
        FALLEN_PRESETS_CLOUD_ICON_GET,
        FALLEN_SEARCH_ICON_GET,
        FALLEN_AIMBOT_TAB_ICON_GET,
        FALLEN_HITFX_SPARK_SHEET_GET,
        FALLEN_HITFX_SMOKERING_SHEET_GET,
        FALLEN_HITFX_PARTICLES_SHEET_GET,
        FALLEN_HITFX_TEST1_SHEET_GET,
        FALLEN_HITFX_TEST2_SHEET_GET,
        FALLEN_HITFX_ICE_SHEET_GET,
        FALLEN_HITFX_CRYSTAL_SHEET_GET,
        FALLEN_BT_WATER_IMAGE_GET,
        FALLEN_GALAXY_IMAGE_GET,
        FALLEN_VISUALS_TAB_ICON_GET,
        FALLEN_MISC_TAB_ICON_GET,
        FALLEN_SILENT_TAB_ICON_GET,
        FALLEN_WORLD_TAB_ICON_GET,
        FALLEN_ARMOR_TAB_ICON_GET,
        FALLEN_HOTKEYS_ICON_GET,
        FALLEN_WORLD_BODY_BAG_ICON,
    }

    _G.FALLEN_IMAGE_PRELOAD_STARTED = true
    _G.FALLEN_IMAGE_PRELOAD_DONE = false
    _G.FALLEN_IMAGE_PRELOAD_INDEX = 0
    _G.FALLEN_IMAGE_PRELOAD_SPECIAL_TOTAL =
        #_G.FALLEN_IMAGE_PRELOAD_SPECIALS
    _G.FALLEN_IMAGE_PRELOAD_TOTAL =
        #_G.FALLEN_IMAGE_PRELOAD_SPECIALS
        + #_G.FALLEN_IMAGE_PRELOAD_QUEUE

    _G.FALLEN_IMAGE_PRELOAD_STATE = {
        stage = "special",
        special_index = 1,
        special_started = 0,
        special_next_try = 0,
        url_index = 1,
        next_url_start = 0,
        inflight = {},
        max_inflight = 12,
        start_interval = 0.0,
        image_timeout = 5.0,
        special_timeout = 2.2,
        max_cache_passes = 3,
        last_tick = tick(),
    }
end

function FALLEN_PRELOAD_HANDLE_STATUS(handle, started, timeout_seconds)
    if not handle then
        return "failed"
    end

    if type(IsImageFailed) == "function" then
        local ok, failed = pcall(IsImageFailed, handle)
        if ok and failed == true then
            return "failed"
        end
    end

    if type(IsImageReady) == "function" then
        local ok, ready = pcall(IsImageReady, handle)
        if ok and ready == true then
            return "ready"
        end
    else
        return "ready"
    end

    if tick() - (tonumber(started) or tick()) >= (tonumber(timeout_seconds) or 6.0) then
        return "timeout"
    end

    return "pending"
end

function FALLEN_PRELOAD_TICK()
    if _G.FALLEN_IMAGE_PRELOAD_STARTED ~= true
        or _G.FALLEN_IMAGE_PRELOAD_DONE == true
    then
        return
    end

    local st = _G.FALLEN_IMAGE_PRELOAD_STATE
    if type(st) ~= "table" then
        _G.FALLEN_IMAGE_PRELOAD_DONE = true
        return
    end

    local now = tick()
    if not st.started_at then
        st.started_at = now
    end

    -- Kick a few async LoadImage requests per frame without blocking on HTTP or waiting for slow CDNs.
    -- Drawing.LoadImage downloads in background C++ threads and UI/ESP features lazy-load on demand.
    if st.special_done ~= true then
        local list = _G.FALLEN_IMAGE_PRELOAD_SPECIALS
        local steps = 0
        while list and list[st.special_index] and steps < 6 do
            local getter = list[st.special_index]
            pcall(getter)
            FALLEN_PRELOAD_FINISH_ONE()
            st.special_index = st.special_index + 1
            steps = steps + 1
        end
        if not list or not list[st.special_index] then
            st.special_done = true
        end
    end

    local kicked = 0
    while kicked < 12 do
        local entry = _G.FALLEN_IMAGE_PRELOAD_QUEUE[st.url_index]
        if not entry then break end
        st.url_index = st.url_index + 1

        local source = type(entry) == "table" and entry.source or entry
        local disk_cache = _G.FALLEN_IMAGE_DISK_CACHE
        local saved = disk_cache and source and disk_cache.lookup(source)
        if source and not _G.FALLEN_IMAGE_PRELOAD_HANDLES[source] and type(LoadImage) == "function" then
            local ok, loaded = pcall(LoadImage, saved or source)
            if ok and loaded then
                _G.FALLEN_IMAGE_PRELOAD_HANDLES[source] = loaded
            end
        end
        FALLEN_PRELOAD_FINISH_ONE()
        kicked = kicked + 1
    end

    local queue_done = not _G.FALLEN_IMAGE_PRELOAD_QUEUE[st.url_index]
    local specials_done = st.special_done == true
    if (queue_done and specials_done) or (now - st.started_at >= 0.45) then
        -- Any remaining icons will lazy-load on demand via async Drawing.LoadImage.
        _G.FALLEN_IMAGE_PRELOAD_INDEX = _G.FALLEN_IMAGE_PRELOAD_TOTAL
        _G.FALLEN_IMAGE_PRELOAD_DONE = true
    end
end

function FALLEN_START_IMAGE_PRELOAD()
    -- Compatibility name used by the loader. No thread and no blocking worker.
    FALLEN_BEGIN_IMAGE_PRELOAD()
end

function FALLEN_PRELOAD_LOADER_IMAGES_ONLY()
    -- On Lua startup preload ONLY the images visible in the loader itself.
    -- Everything from the real menu is loaded later, after the user presses Load.
    if type(FALLEN_LOADER_RESOLVE_IMAGE_URL) == "function" then
        pcall(function()
            local source =
                _G.FALLEN_LOADER_PRODUCT_PAGE_URL

            if source and source ~= "" then
                _G.FALLEN_LOADER_PRODUCT_IMAGE_URL =
                    FALLEN_LOADER_RESOLVE_IMAGE_URL(source)
                    or source

                if not _G.FALLEN_LOADER_PRODUCT_IMAGE
                    and type(LoadImage) == "function"
                then
                    _G.FALLEN_LOADER_PRODUCT_IMAGE =
                        LoadImage(
                            _G.FALLEN_LOADER_PRODUCT_IMAGE_URL
                        )
                end
            end
        end)

        pcall(function()
            local source =
                _G.FALLEN_LOADER_HEADER_LOGO_PAGE_URL

            if source and source ~= "" then
                _G.FALLEN_LOADER_HEADER_LOGO_IMAGE_URL =
                    FALLEN_LOADER_RESOLVE_IMAGE_URL(source)
                    or source

                if not _G.FALLEN_LOADER_HEADER_LOGO_IMAGE
                    and type(LoadImage) == "function"
                then
                    _G.FALLEN_LOADER_HEADER_LOGO_IMAGE =
                        LoadImage(
                            _G.FALLEN_LOADER_HEADER_LOGO_IMAGE_URL
                        )
                end
            end
        end)
    end
end

-- Only loader visuals are warmed up immediately.
FALLEN_PRELOAD_LOADER_IMAGES_ONLY()

do
    -- =====================================================
    -- NL-source loader port for the custom Lua Drawing API
    -- =====================================================
    -- Visual layout and timings are taken from the supplied C++ loader:
    --   Splash -> Expanding -> Ready -> Exiting
    --   200x200 splash, 500x400 dashboard, 15px outer rounding
    --   source cubic easing / modal / inject timings / hover behavior
    -- Blur is intentionally omitted because this Lua API has no blur primitive.
    --
    -- Keep the entire loader in one table so this block consumes only one
    -- additional active local in the main Lua chunk (important near Lua's
    -- local-variable limit).
    local L = {
        phase = "Splash",
        splash_t = 0,
        expand_t = 0,
        content_alpha = 0,
        content_t = 0,
        loader_alpha = 1,
        window_alpha = 0,
        hide_t = 0,
        boot_fade_t = 0,
        exit_from_alpha = 1,
        win_w = 200,
        win_h = 200,
        target_w = 500,
        target_h = 400,
        exit_done = false,
        hidden = false,
        launch_success = false,
        last_time = tick(),
        time_sec = 0,

        cx = nil,
        cy = nil,
        drag = false,
        drag_off_x = 0,
        drag_off_y = 0,
        prev_lmb = false,

        close_hover = 0,
        minimize_hover = 0,
        site_hover = 0,
        discord_hover = 0,
        telegram_hover = 0,
        community_hover = 0,
        api_hover = 0,

        modal = {
            open = false,
            closing = false,
            open_time = 0,
            close_time = 0,
            reopen_block_until = 0,
            alpha = 0,
            branch_menu = false,
            branch_t = 0,
            branch_hover = 0,
        },

        inject = {
            active = false,
            show_content = false,
            start_time = 0,
            content_alpha = 1,
            modal_w = 450,
            modal_h = 350,
            logo_alpha = 0,
            progress = 0,
        },

        -- Kept across injections; the stamp is only changed on a successful Load.
        last_launch_at = nil,
        last_launch_file = "C:\\blueberry\\scripts\\fallen_last_launch.cfg",

        -- Exact colors from Theme.h.
        theme = {
            bg = {0.000, 0.010, 0.010},
            accent = {93 / 255, 123 / 255, 200 / 255},
            card = {0.016, 0.035, 0.059},
            outline = {0.067, 0.075, 0.090},
            text = {1.000, 1.000, 1.000},
            muted = {0.600, 0.600, 0.600},
            dim = {0.700, 0.700, 0.700},
            soft = {0.850, 0.850, 0.850},
            hover = {230 / 255, 230 / 255, 230 / 255},
            caption = {0.450, 0.450, 0.480},
            progress_track = {1.000, 1.000, 1.000},
            progress_fill = {0.930, 0.560, 0.200},
            link = {108 / 255, 132 / 255, 186 / 255},
            button = {72 / 255, 118 / 255, 214 / 255},
            branch_icon = {0.780, 0.800, 0.860},
            branch_label = {0.920, 0.920, 0.940},
            popup_border = {0.040, 0.050, 0.070},
        },
    }

    -- Calendar time is persistent across Lua injections; tick() is only
    -- monotonic process time and must not be saved as a wall-clock stamp.
    function L.clock_now()
        if type(os) ~= "table" or type(os.time) ~= "function" then
            return nil
        end
        local ok, stamp = pcall(os.time)
        if ok and type(stamp) == "number" and stamp >= 1000000000 then
            return math.floor(stamp)
        end
        return nil
    end

    function L.restore_last_launch()
        if type(read_file) ~= "function" then return end
        local ok, stored = pcall(read_file, L.last_launch_file)
        if not ok or type(stored) ~= "string" then return end
        -- Reject nonnumeric data and impossible timestamps.
        local digits = stored:match("^%s*(%d+)%s*$")
        if not digits then return end
        local stamp = tonumber(digits)
        local now = L.clock_now()
        if stamp and now and stamp >= 1000000000
            and stamp <= now + 120 then
            L.last_launch_at = stamp
        end
    end

    function L.save_last_launch()
        local now = L.clock_now()
        if not now then return end
        L.last_launch_at = now
        if type(write_file) == "function" then
            pcall(write_file, L.last_launch_file, tostring(now))
        end
    end

    function L.last_launch_label()
        local stamp = L.last_launch_at
        if not stamp then return "Never" end
        local now = L.clock_now()
        if not now then return "Unknown" end
        local elapsed = math.max(0, now - stamp)
        if elapsed < 5 then return "Just now" end
        if elapsed < 60 then
            return tostring(elapsed) .. " seconds ago"
        end
        local count, unit
        if elapsed < 3600 then
            count, unit = math.floor(elapsed / 60), "minute"
        elseif elapsed < 86400 then
            count, unit = math.floor(elapsed / 3600), "hour"
        elseif elapsed < 604800 then
            count, unit = math.floor(elapsed / 86400), "day"
        elseif elapsed < 2592000 then
            count, unit = math.floor(elapsed / 604800), "week"
        elseif elapsed < 31536000 then
            count, unit = math.floor(elapsed / 2592000), "month"
        else
            count, unit = math.floor(elapsed / 31536000), "year"
        end
        return tostring(count) .. " " .. unit
            .. (count == 1 and " ago" or "s ago")
    end

    L.restore_last_launch()

    function L.clamp01(t)
        if t < 0 then return 0 end
        if t > 1 then return 1 end
        return t
    end

    function L.clamp(v, a, b)
        if v < a then return a end
        if v > b then return b end
        return v
    end

    function L.ease_in_out_cubic(t)
        t = L.clamp01(t)
        if t < 0.5 then
            return 4 * t * t * t
        end
        return 1 - ((-2 * t + 2) ^ 3) / 2
    end

    function L.bezier_1d(t, a, b)
        local u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    end

    function L.bezier_1d_deriv(t, a, b)
        local u = 1 - t
        return 3 * u * u * a + 6 * u * t * (b - a) + 3 * t * t * (1 - b)
    end

    function L.cubic_bezier_ease(x, x1, y1, x2, y2)
        x = L.clamp01(x)
        if x <= 0 then return 0 end
        if x >= 1 then return 1 end

        local t = x
        for _ = 1, 8 do
            local x_est = L.bezier_1d(t, x1, x2) - x
            local dx = L.bezier_1d_deriv(t, x1, x2)
            if math.abs(dx) < 0.000001 then
                break
            end
            t = L.clamp01(t - x_est / dx)
        end

        return L.bezier_1d(t, y1, y2)
    end

    function L.ease_out_expand(t)
        t = L.clamp01(t)
        local e = L.cubic_bezier_ease(t, 0.22, 1.0, 0.36, 1.0)
        if t <= 0.55 then
            return e
        end

        local mid_t = 0.55
        local mid = L.cubic_bezier_ease(mid_t, 0.22, 1.0, 0.36, 1.0)
        local u = (t - mid_t) / (1 - mid_t)
        u = u * u * (3 - 2 * u)
        return mid + (1 - mid) * u
    end

    function L.lerp(a, b, t)
        return a + (b - a) * L.clamp01(t)
    end

    function L.hover_step(v, hovered, dt, speed)
        speed = speed or 10
        if hovered then
            return L.clamp01(v + speed * dt)
        end
        return L.clamp01(v - speed * dt)
    end

    function L.mix_color(a, b, t)
        return {
            L.lerp(a[1], b[1], t),
            L.lerp(a[2], b[2], t),
            L.lerp(a[3], b[3], t),
        }
    end

    function L.inside(mx, my, x, y, w, h)
        return mx >= x and mx <= x + w and my >= y and my <= y + h
    end

    function L.mouse_pos()
        -- Use the same mouse-coordinate helper as the working Fallen menu.
        if type(mouse_pos) == "function" then
            local ok, mx, my = pcall(mouse_pos)
            if ok then
                mx = tonumber(mx)
                my = tonumber(my)
                if mx and my then
                    return mx, my
                end
            end
        end

        return -10000, -10000
    end

    function L.lmb_down()
        if type(key_down) == "function" then
            local ok, down = pcall(key_down, 0x01)
            if ok then
                return down == true
            end
        end
        return false
    end

    -- Non-overlapping rounded fill so window/modal fades do not create the
    -- dark alpha seams that overlapping circles + boxes would produce.
    function L.rounded_fill(x, y, w, h, r, c, a)
        if w <= 0 or h <= 0 or a <= 0 then return end
        r = math.floor(L.clamp(r or 0, 0, math.min(w, h) * 0.5))
        if r <= 0 then
            DrawBoxFilled(x, y, x + w, y + h, c[1], c[2], c[3], a)
            return
        end

        DrawBoxFilled(x + r, y, x + w - r, y + h, c[1], c[2], c[3], a)
        if h - r * 2 > 0 then
            DrawBoxFilled(x, y + r, x + r, y + h - r, c[1], c[2], c[3], a)
            DrawBoxFilled(x + w - r, y + r, x + w, y + h - r, c[1], c[2], c[3], a)
        end

        local rr = r * r
        for i = 0, r - 1 do
            local top_dy = (i + 0.5) - r
            local top_dx = math.sqrt(math.max(0, rr - top_dy * top_dy))
            local bot_dy = i + 0.5
            local bot_dx = math.sqrt(math.max(0, rr - bot_dy * bot_dy))

            if top_dx > 0 then
                DrawBoxFilled(x + r - top_dx, y + i, x + r, y + i + 1, c[1], c[2], c[3], a)
                DrawBoxFilled(x + w - r, y + i, x + w - r + top_dx, y + i + 1, c[1], c[2], c[3], a)
            end

            if bot_dx > 0 then
                local by = y + h - r + i
                DrawBoxFilled(x + r - bot_dx, by, x + r, by + 1, c[1], c[2], c[3], a)
                DrawBoxFilled(x + w - r, by, x + w - r + bot_dx, by + 1, c[1], c[2], c[3], a)
            end
        end
    end

    function L.arc(cx, cy, r, a0, a1, c, alpha, thickness)
        if type(DrawLine) ~= "function" then return end
        local segs = 8
        local px = cx + math.cos(a0) * r
        local py = cy + math.sin(a0) * r
        for i = 1, segs do
            local t = i / segs
            local ang = a0 + (a1 - a0) * t
            local nx = cx + math.cos(ang) * r
            local ny = cy + math.sin(ang) * r
            DrawLine(px, py, nx, ny, c[1], c[2], c[3], alpha, thickness)
            px, py = nx, ny
        end
    end

    function L.rounded_outline(x, y, w, h, r, c, a, thickness)
        if type(DrawLine) ~= "function" or a <= 0 then return end
        r = L.clamp(r or 0, 0, math.min(w, h) * 0.5)
        thickness = thickness or 1

        DrawLine(x + r, y, x + w - r, y, c[1], c[2], c[3], a, thickness)
        DrawLine(x + r, y + h, x + w - r, y + h, c[1], c[2], c[3], a, thickness)
        DrawLine(x, y + r, x, y + h - r, c[1], c[2], c[3], a, thickness)
        DrawLine(x + w, y + r, x + w, y + h - r, c[1], c[2], c[3], a, thickness)

        L.arc(x + r, y + r, r, math.pi, math.pi * 1.5, c, a, thickness)
        L.arc(x + w - r, y + r, r, math.pi * 1.5, math.pi * 2, c, a, thickness)
        L.arc(x + w - r, y + h - r, r, 0, math.pi * 0.5, c, a, thickness)
        L.arc(x + r, y + h - r, r, math.pi * 0.5, math.pi, c, a, thickness)
    end

    function L.text(x, y, value, c, a)
        if a <= 0 then return end
        DrawText(x, y, tostring(value or ""), c[1], c[2], c[3], a)
    end

    function L.text_center(cx, y, value, c, a)
        -- Drawing API has no text measurement/font metrics. This estimate only
        -- positions source labels; animation/timing/layout dimensions stay exact.
        local s = tostring(value or "")
        L.text(cx - (#s * 3.25), y, s, c, a)
    end

    function L.image_ready(handle)
        if not handle or type(IsImageReady) ~= "function" then return false end
        local ok, ready = pcall(IsImageReady, handle)
        return ok and ready == true
    end

    function L.draw_product(x, y, size, alpha, rounding)
        local h = _G.FALLEN_LOADER_PRODUCT_IMAGE
        if h and L.image_ready(h) and type(DrawImage) == "function" then
            pcall(DrawImage, h, x, y, size, size, 1, 1, 1, alpha, rounding or 5)
            return true
        end

        L.rounded_fill(x, y, size, size, rounding or 5, L.theme.accent, alpha * 0.85)
        L.text_center(x + size * 0.5, y + size * 0.25, "F", L.theme.text, alpha)
        return false
    end

    function L.draw_avatar(x, y, size, alpha)
        if type(update_profile) == "function" then
            pcall(update_profile)
        end

        local h = PROFILE and PROFILE.avatar or nil
        if h and L.image_ready(h) and type(DrawImage) == "function" then
            pcall(DrawImage, h, x, y, size, size, 1, 1, 1, alpha, size * 0.5)
            return
        end

        DrawCircleFilled(x + size * 0.5, y + size * 0.5, size * 0.5,
            L.theme.card[1], L.theme.card[2], L.theme.card[3], alpha)
        DrawCircleFilled(x + size * 0.5, y + size * 0.5, size * 0.46,
            L.theme.accent[1], L.theme.accent[2], L.theme.accent[3], alpha * 0.55)

        local name = PROFILE and PROFILE.name or "F"
        local first = string.sub(tostring(name), 1, 1)
        if first == "" then first = "F" end
        L.text_center(x + size * 0.5, y + size * 0.33, string.upper(first), L.theme.text, alpha)
    end

    function L.draw_spinner(cx, cy, alpha)
        if type(DrawLine) ~= "function" or alpha <= 0 then return end
        -- A smooth contiguous arc; the old implementation joined the head
        -- to the first tail point across a big gap and looked segmented.
        local radius = 19
        local segment_count = 112
        local tail_angle = math.pi * 1.55
        local rotation = L.time_sec * 5.8
        local thickness = 3
        for i = 0, segment_count - 1 do
            local t0 = i / segment_count
            local t1 = (i + 1) / segment_count
            local angle0 = rotation - t0 * tail_angle
            local angle1 = rotation - t1 * tail_angle
            local x0 = cx + math.cos(angle0) * radius
            local y0 = cy + math.sin(angle0) * radius
            local x1 = cx + math.cos(angle1) * radius
            local y1 = cy + math.sin(angle1) * radius
            local opacity = alpha * (1 - (t0 + t1) * 0.5) ^ 1.4
            DrawLine(x0, y0, x1, y1,
                L.theme.accent[1], L.theme.accent[2], L.theme.accent[3],
                opacity, thickness)
        end
    end

    function L.begin_exit(success)
        if L.phase == "Exiting" or L.exit_done then return end
        L.launch_success = success == true
        L.phase = "Exiting"
        L.hide_t = 0
        L.exit_done = false
        L.exit_from_alpha = L.window_alpha
    end

    function L.tick_boot(dt)
        if L.phase == "Exiting" then
            L.hide_t = L.clamp01(L.hide_t + dt / 0.28)
            L.window_alpha = L.exit_from_alpha * (1 - L.ease_in_out_cubic(L.hide_t))
            if L.hide_t >= 1 then
                L.window_alpha = 0
                L.exit_done = true
            end
            return
        end

        if L.phase == "Splash" or L.phase == "Expanding" then
            L.boot_fade_t = L.clamp01(L.boot_fade_t + dt / 0.20)
            L.window_alpha = L.ease_in_out_cubic(L.boot_fade_t)
        elseif L.phase == "Ready" then
            L.window_alpha = 1
        end

        if L.phase == "Splash" then
            L.splash_t = L.clamp01(L.splash_t + dt / 0.65)
            L.loader_alpha = 1
            L.content_alpha = 0
            L.content_t = 0
            L.win_w = 200
            L.win_h = 200

            if L.splash_t >= 1 then
                L.phase = "Expanding"
                L.expand_t = 0
            end
        elseif L.phase == "Expanding" then
            L.expand_t = L.clamp01(L.expand_t + dt / 0.32)
            local t = L.ease_out_expand(L.expand_t)
            L.win_w = math.floor(200 + (L.target_w - 200) * t + 0.5)
            L.win_h = math.floor(200 + (L.target_h - 200) * t + 0.5)
            L.loader_alpha = 1 - t

            if t > 0.88 then
                L.content_t = L.clamp01((t - 0.88) / 0.12) * 0.08
                L.content_alpha = L.ease_in_out_cubic(L.content_t)
            else
                L.content_t = 0
                L.content_alpha = 0
            end

            if L.expand_t >= 1 then
                L.win_w = L.target_w
                L.win_h = L.target_h
                L.loader_alpha = 0
                L.phase = "Ready"
                if L.content_t < 0.08 then L.content_t = 0.08 end
                L.content_alpha = L.ease_in_out_cubic(L.content_t)
            end
        elseif L.phase == "Ready" then
            L.content_t = L.clamp01(L.content_t + dt / 0.40)
            L.content_alpha = L.ease_in_out_cubic(L.content_t)
            L.loader_alpha = 0
        end
    end

    function L.tick_inject(now)
        if not L.inject.active then return end

        local elapsed = now - L.inject.start_time
        local fade_out = 0.280
        local shrink = 0.320
        local fade_in = 0.360
        local fade_out_end = fade_out
        local shrink_end = fade_out + shrink

        if elapsed < fade_out_end then
            L.inject.show_content = false
            L.inject.modal_w = 450
            L.inject.modal_h = 350
            L.inject.logo_alpha = 0
            L.inject.progress = 0
            L.inject.content_alpha = 1 - L.ease_in_out_cubic(elapsed / fade_out)
            return
        end

        if elapsed < shrink_end then
            L.inject.show_content = false
            L.inject.content_alpha = 0
            L.inject.logo_alpha = 0
            local t = L.ease_out_expand((elapsed - fade_out_end) / shrink)
            L.inject.modal_w = 450 + (350 - 450) * t
            L.inject.modal_h = 350 + (200 - 350) * t
            return
        end

        L.inject.show_content = true
        L.inject.modal_w = 350
        L.inject.modal_h = 200
        L.inject.content_alpha = 0

        local local_t = elapsed - shrink_end
        L.inject.logo_alpha =
            L.ease_in_out_cubic(
                math.min(
                    1,
                    local_t / fade_in
                )
            )

        -- Real loading starts here: after pressing Load, sequentially preload
        -- every image used by the main menu without freezing the game.
        if _G.FALLEN_IMAGE_PRELOAD_STARTED ~= true then
            pcall(
                FALLEN_START_IMAGE_PRELOAD
            )
        end

        -- Hard frame budget: this returns immediately every render frame.
        pcall(
            FALLEN_PRELOAD_TICK
        )

        local total =
            tonumber(_G.FALLEN_IMAGE_PRELOAD_TOTAL)
            or 0

        local done =
            tonumber(_G.FALLEN_IMAGE_PRELOAD_INDEX)
            or 0

        if total > 0 then
            L.inject.progress =
                L.clamp01(
                    done / total
                )
        else
            -- Small visual seed while the preload worker builds the queue.
            L.inject.progress =
                math.min(
                    0.08,
                    L.inject.logo_alpha * 0.08
                )
        end

        if _G.FALLEN_IMAGE_PRELOAD_DONE == true then
            L.inject.progress = 1
            L.inject.active = false
            L.inject.show_content = true
            L.inject.logo_alpha = 1
            _G.FallenSurvivalLoaded = true
            L.save_last_launch()
            L.begin_exit(true)
        end
    end

    function L.modal_open(now)
        if now < (L.modal.reopen_block_until or 0) then return end
        L.modal.open = true
        L.modal.closing = false
        L.modal.open_time = now
        L.modal.alpha = 0
        L.modal.branch_menu = false
        L.modal.branch_t = 0
        L.modal.branch_hover = 0
        L.inject.active = false
        L.inject.show_content = false
        L.inject.content_alpha = 1
        L.inject.modal_w = 450
        L.inject.modal_h = 350
        L.inject.logo_alpha = 0
        L.inject.progress = 0
    end

    function L.modal_close(now)
        if L.inject.active or L.modal.closing then return end
        L.modal.branch_menu = false
        L.modal.closing = true
        L.modal.close_time = now
    end

    function L.tick_modal(now, dt)
        if not L.modal.open and not L.modal.closing then
            return
        end

        L.tick_inject(now)

        local modal_t
        if L.modal.closing then
            modal_t = 1 - math.min((now - L.modal.close_time) / 0.300, 1)
        else
            modal_t = math.min((now - L.modal.open_time) / 0.300, 1)
        end
        L.modal.alpha = L.ease_in_out_cubic(modal_t)

        if modal_t <= 0 and L.modal.closing then
            L.modal.open = false
            L.modal.closing = false
            L.modal.alpha = 0
            L.modal.branch_menu = false
            L.modal.branch_t = 0
            L.modal.branch_hover = 0
            L.modal.reopen_block_until = now + 0.280
            L.inject.active = false
            L.inject.show_content = false
            return
        end

        local step = dt / 0.20
        if L.modal.branch_menu then
            L.modal.branch_t = math.min(1, L.modal.branch_t + step)
        else
            L.modal.branch_t = math.max(0, L.modal.branch_t - step)
        end
    end

    function L.draw_logo_and_header(x, y, alpha)
        local drew_logo = false
        local h = _G.FALLEN_LOADER_HEADER_LOGO_IMAGE

        if h and L.image_ready(h) and type(DrawImage) == "function" then
            -- Keep the square source canvas, but match the original loader:
            -- small logo tucked into the top-left corner.
            pcall(DrawImage, h, x + 7, y + 1, 56, 56, 1, 1, 1, alpha, 0)
            drew_logo = true
        end

        if not drew_logo then
            -- Fallback while the image is still loading.
            L.text(x + 18, y + 15, "FL", L.theme.accent, alpha)
            L.text(x + 20, y + 15, "FL", L.theme.text, alpha)
        end

        L.text(x + 165, y + 20, "Subscription", L.theme.text, alpha * 0.90)
        L.text(x + 165, y + 45, "Available subscriptions", L.theme.muted, alpha)
    end

    function L.draw_side_links(x, y, alpha, mx, my, click, dt, modal_open)
        local rows = {
            {"Site", 50, "site_hover"},
            {"Discord", 70, "discord_hover"},
            {"Telegram", 80, "telegram_hover"},
        }

        local yy = 100
        for i = 1, #rows do
            local row = rows[i]
            local hot = L.inside(mx, my, x + 20, y + yy, row[2], 20)
            L[row[3]] = L.hover_step(L[row[3]] or 0, hot, dt, 10)
            local col = L.mix_color(L.theme.dim, L.theme.text, L[row[3]] or 0)
            L.text(x + 20, y + yy, row[1], col, alpha)
            -- Source opens URLs here. The custom Lua API has no shell/browser
            -- primitive, so the visual/hover behavior is preserved and no
            -- substitute action is invented.
            if click and hot and not modal_open then
                -- intentionally no-op
            end
            yy = yy + 35
        end
    end

    function L.draw_product_card(x, y, alpha, mx, my, click, now)
        local start_x = 165
        local card_x = x + start_x
        local card_y = y + 100
        local card_w = 500 - start_x - 20
        local card_h = 80

        L.rounded_fill(card_x, card_y, card_w, card_h, 10, L.theme.card, alpha)
        L.rounded_outline(card_x, card_y, card_w, card_h, 10, L.theme.outline, alpha, 1.5)

        L.text(card_x + 15, card_y + 10, "Fallen survival", L.theme.text, alpha)
        L.text(card_x + 15, card_y + 35, "Lifetime", L.theme.muted, alpha)
        L.draw_product(card_x + card_w - 30, card_y + 10, 20, alpha, 5)

        if click
            and not L.modal.open
            and not L.modal.closing
            and now >= (L.modal.reopen_block_until or 0)
            and L.inside(mx, my, card_x, card_y, card_w, card_h)
        then
            L.modal_open(now)
        end
    end

    function L.draw_avatar_footer(x, y, alpha)
        local image_size = 40
        local ax = x + 20
        local ay = y + 400 - image_size - 25
        L.draw_avatar(ax, ay, image_size, alpha)

        local name = PROFILE and PROFILE.name or "Player"
        if name == "Loading..." then name = "Player" end
        L.text(ax + image_size + 10, ay + 12, name, L.theme.text, alpha * 0.90)
    end

    function L.draw_window_chrome(x, y, alpha, mx, my, click, dt, modal_open)
        local close_hot = L.inside(mx, my, x + 500 - 35, y + 20, 20, 20)
        local min_hot = L.inside(mx, my, x + 500 - 60, y + 25, 20, 20)
        L.close_hover = L.hover_step(L.close_hover, close_hot, dt, 10)
        L.minimize_hover = L.hover_step(L.minimize_hover, min_hot, dt, 10)

        local close_col = L.mix_color(L.theme.dim, L.theme.text, L.close_hover)
        local min_col = L.mix_color(L.theme.dim, L.theme.text, L.minimize_hover)

        DrawLine(x + 470, y + 25, x + 480, y + 35,
            close_col[1], close_col[2], close_col[3], alpha, 2)
        DrawLine(x + 470, y + 35, x + 480, y + 25,
            close_col[1], close_col[2], close_col[3], alpha, 2)
        DrawLine(x + 445, y + 30, x + 457, y + 30,
            min_col[1], min_col[2], min_col[3], alpha, 2)

        if click and close_hot and not modal_open then
            L.begin_exit(false)
        end

        -- Source minimizes the OS window here. There is no minimize primitive
        -- in the supplied Lua API; keep the source button/hover, no fake action.
        if click and min_hot and not modal_open then
            -- intentionally no-op
        end
    end

    function L.draw_dashboard(x, y, alpha, mx, my, click, dt, now)
        L.draw_logo_and_header(x, y, alpha)
        L.draw_side_links(x, y, alpha, mx, my, click, dt, L.modal.open or L.modal.closing)
        L.draw_product_card(x, y, alpha, mx, my, click, now)
        L.draw_avatar_footer(x, y, alpha)
        L.draw_window_chrome(x, y, alpha, mx, my, click, dt, L.modal.open or L.modal.closing)
    end

    function L.draw_dim(x, y, alpha)
        if not L.modal.open and not L.modal.closing then return end
        local dim = L.modal.alpha * 0.55 * alpha

        -- Keep the modal dim layer inside the same rounded 500x400 loader
        -- silhouette instead of drawing a square overlay over rounded corners.
        L.rounded_fill(x, y, 500, 400, 15, {0, 0, 0}, dim)
    end

    function L.draw_git_branch_icon(cx, cy, size, c, alpha)
        local radius = size * 0.13
        local thickness = 1.25
        local bx, by = cx - size * 0.08, cy + size * 0.34
        local tx, ty = cx - size * 0.08, cy - size * 0.34
        local fx, fy = cx - size * 0.08, cy + size * 0.02
        local ex, ey = cx + size * 0.10, cy - size * 0.08
        local sx, sy = cx + size * 0.34, cy - size * 0.26

        DrawLine(bx, by, tx, ty, c[1], c[2], c[3], alpha, thickness)
        DrawLine(fx, fy, ex, ey, c[1], c[2], c[3], alpha, thickness)
        DrawLine(ex, ey, sx, sy, c[1], c[2], c[3], alpha, thickness)
        DrawCircleFilled(bx, by, radius, c[1], c[2], c[3], alpha)
        DrawCircleFilled(tx, ty, radius, c[1], c[2], c[3], alpha)
        DrawCircleFilled(sx, sy, radius, c[1], c[2], c[3], alpha)
    end

    function L.draw_footer_links(mx0, my0, load_y, alpha, mx, my, click, dt)
        local community = "Community"
        local api = "API Documentation"
        local left_x = mx0 + 20
        local text_y = load_y + 8
        local cw = #community * 6.5
        local aw = #api * 6.5
        local hot_c = L.inside(mx, my, left_x, text_y - 3, cw, 20)
        local hot_a = L.inside(mx, my, left_x + cw + 15, text_y - 3, aw, 20)

        L.community_hover = L.hover_step(L.community_hover, hot_c, dt, 10)
        L.api_hover = L.hover_step(L.api_hover, hot_a, dt, 10)

        local cc = L.mix_color(L.theme.dim, L.theme.hover, L.community_hover)
        local ac = L.mix_color(L.theme.dim, L.theme.hover, L.api_hover)
        L.text(left_x, text_y, community, cc, alpha)
        L.text(left_x + cw + 15, text_y, api, ac, alpha)

        if click and (hot_c or hot_a) and not L.inject.active then
            -- Source opens URLs. No shell/browser API exists here.
        end
    end

    function L.draw_loading_gradient(cx, y, alpha)
        -- Static loading label: no gradient/shimmer animation.
        L.text_center(cx, y, "Loading", L.theme.caption, alpha)
    end

    function L.draw_inject(mx0, my0, modal_w, modal_h, alpha)
        local logo_size = 44
        local text = "Loading"
        local text_w = #text * 6.5
        local bar_h = 3

        -- The source loader sized the bar from the old long caption
        -- ("The game will start automatically"). After changing the caption
        -- to "Loading", keeping that formula made the bar collapse to ~33 px.
        -- Keep the original visual scale instead of tying it to caption length.
        local bar_w = 150
        local gap_logo_bar = 14
        local gap_bar_text = 12
        local total_h = logo_size + gap_logo_bar + bar_h + gap_bar_text + 13
        local group_y = my0 + (modal_h - total_h) * 0.5
        local logo_x = mx0 + (modal_w - logo_size) * 0.5

        L.draw_product(logo_x, group_y, logo_size, alpha, 10)

        local bar_x = mx0 + (modal_w - bar_w) * 0.5
        local bar_y = group_y + logo_size + gap_logo_bar
        L.rounded_fill(bar_x, bar_y, bar_w, bar_h, bar_h * 0.5,
            L.theme.progress_track, 0.06 * alpha)

        local fill_w = bar_w * L.inject.progress
        if fill_w > 0.5 then
            L.rounded_fill(bar_x, bar_y, fill_w, bar_h, bar_h * 0.5,
                L.theme.progress_fill, alpha)
        end

        L.draw_loading_gradient(mx0 + modal_w * 0.5,
            bar_y + bar_h + gap_bar_text, alpha)
    end

    function L.draw_branch_popup(mx0, my0, modal_w, modal_h, alpha, mx, my, click, dt, now)
        local menu_t = L.ease_in_out_cubic(L.modal.branch_t)
        if menu_t <= 0.001 then
            L.modal.branch_hover = 0
            return false
        end

        local load_x = mx0 + modal_w - 20 - 100
        local load_y = my0 + modal_h - 20 - 30
        local pop_w = 108
        local pop_h = 42
        local pop_bottom = load_y + 30 + 2
        local pop_right = load_x + 100 + 2
        local slide = (1 - menu_t) * 10
        local px = pop_right - pop_w
        local py = pop_bottom - pop_h + slide
        local pa = alpha * menu_t

        L.rounded_fill(px, py, pop_w, pop_h, 5, L.theme.card, pa)
        L.rounded_outline(px, py, pop_w, pop_h, 5, L.theme.popup_border, pa, 1)

        local r0x, r0y = px + 3, py + 6
        local r1x, r1y = px + pop_w - 3, r0y + 30
        local interactive = L.modal.branch_menu and L.modal.branch_t > 0.55
        local hot = interactive and L.inside(mx, my, r0x, r0y, r1x - r0x, r1y - r0y)
        local target = (interactive and hot) and 1 or 0
        L.modal.branch_hover = L.modal.branch_hover
            + (target - L.modal.branch_hover) * math.min(1, 14 * dt)

        if L.modal.branch_hover > 0.01 then
            L.rounded_fill(r0x, r0y, r1x - r0x, r1y - r0y, 4,
                L.theme.text, 0.08 * L.modal.branch_hover * pa)
        end

        L.draw_git_branch_icon(r0x + 10 + 7 - 3, r0y + 15, 14,
            L.theme.branch_icon, pa)
        L.text(r0x + 10 + 14 + 2, r0y + 8, "Release", L.theme.branch_label, pa)

        if click and hot and not L.inject.active then
            L.modal.branch_menu = false
        elseif click and interactive and not L.inside(mx, my, px, py, pop_w, pop_h) then
            local bx = load_x - 8 - 30
            local by = load_y
            if not L.inside(mx, my, bx, by, 30, 30) then
                L.modal.branch_menu = false
            end
        end

        return L.inside(mx, my, px, py, pop_w, pop_h)
    end

    function L.draw_modal(x, y, global_alpha, mx, my, click, dt, now)
        if not L.modal.open and not L.modal.closing then return end

        local modal_w = L.inject.modal_w
        local modal_h = L.inject.modal_h
        local modal_x = x + (500 - modal_w) * 0.5
        local modal_y = y + (400 - modal_h) * 0.5
        local modal_alpha = L.modal.alpha * global_alpha
        local content_alpha = L.inject.content_alpha

        L.draw_dim(x, y, global_alpha)
        L.rounded_fill(modal_x, modal_y, modal_w, modal_h, 10,
            L.theme.card, modal_alpha)
        L.rounded_outline(modal_x, modal_y, modal_w, modal_h, 10,
            L.theme.outline, modal_alpha, 1.5)

        if L.inject.show_content then
            L.draw_inject(modal_x, modal_y, modal_w, modal_h,
                modal_alpha * L.inject.logo_alpha)
            return
        end

        local body_alpha = modal_alpha * content_alpha
        L.draw_product(modal_x + 20, modal_y + 20, 40, body_alpha, 10)
        L.text(modal_x + 70, modal_y + 27, "Fallen survival", L.theme.text, body_alpha)

        -- Source metadata columns.
        local base_y = modal_y + 100
        local line_sp = 25
        local left_x = modal_x + 20
        local value_x = modal_x + 102
        local labels = {"Branch:", "Updated:", "Valid Until:", "Last Launch:"}
        local values = {"Release", "Today", "Lifetime", L.last_launch_label()}
        for i = 1, 4 do
            L.text(left_x, base_y + (i - 1) * line_sp, labels[i], L.theme.soft, body_alpha)
            L.text(value_x, base_y + (i - 1) * line_sp, values[i], L.theme.link, body_alpha)
        end

        local change_x = modal_x + 255
        L.text(change_x, base_y, "Today", L.theme.text, body_alpha)
        L.text(change_x, base_y + 23, "Fallen-lua loader", L.theme.dim, body_alpha)
        L.text(change_x, base_y + 42, "Ready to launch", L.theme.dim, body_alpha)

        local btn_h = 30
        local load_w = 100
        local branch_sz = 30
        local btn_gap = 8
        local load_x = modal_x + modal_w - 20 - load_w
        local load_y = modal_y + modal_h - 20 - btn_h
        local branch_x = load_x - btn_gap - branch_sz
        local branch_y = load_y
        local branch_hot = L.inside(mx, my, branch_x, branch_y, branch_sz, branch_sz)
        local load_hot = L.inside(mx, my, load_x, load_y, load_w, btn_h)

        if click and branch_hot and not L.inject.active and not L.modal.closing then
            L.modal.branch_menu = not L.modal.branch_menu
        end

        local menu_t = L.ease_in_out_cubic(L.modal.branch_t)
        local load_blocked = menu_t > 0.001
        local ba = (branch_hot or L.modal.branch_menu) and 1 or 0.92
        L.rounded_fill(branch_x, branch_y, branch_sz, branch_sz, 5,
            L.theme.button, body_alpha * ba)

        local ccx = branch_x + branch_sz * 0.5
        local ccy = branch_y + branch_sz * 0.5 + 0.5
        DrawLine(ccx - 4.2, ccy - 0.84, ccx, ccy + 2.4,
            L.theme.text[1], L.theme.text[2], L.theme.text[3], body_alpha, 1.4)
        DrawLine(ccx, ccy + 2.4, ccx + 4.2, ccy - 0.84,
            L.theme.text[1], L.theme.text[2], L.theme.text[3], body_alpha, 1.4)

        local load_alpha = body_alpha
        local load_mul = load_hot and 0.90 or 1.0
        L.rounded_fill(load_x, load_y, load_w, btn_h, 5,
            L.theme.button, load_alpha * load_mul)
        L.text_center(load_x + load_w * 0.5, load_y + 8, "Load", L.theme.text, load_alpha)

        if click and load_hot and not load_blocked and not L.inject.active and not L.modal.closing then
            L.modal.branch_menu = false
            L.modal.branch_t = 0
            _G.FALLEN_IMAGE_PRELOAD_STARTED = false
            _G.FALLEN_IMAGE_PRELOAD_DONE = false
            _G.FALLEN_IMAGE_PRELOAD_INDEX = 0
            _G.FALLEN_IMAGE_PRELOAD_TOTAL = 0
            _G.FALLEN_IMAGE_PRELOAD_SPECIAL_TOTAL = 0
            _G.FALLEN_IMAGE_PRELOAD_STATE = nil
            _G.FALLEN_IMAGE_PRELOAD_SPECIALS = nil
            L.inject.active = true
            L.inject.start_time = now
            L.inject.modal_w = 450
            L.inject.modal_h = 350
            L.inject.content_alpha = 1
            L.inject.logo_alpha = 0
            L.inject.progress = 0
            L.inject.show_content = false
        end

        L.draw_footer_links(modal_x, modal_y, load_y, body_alpha, mx, my, click, dt)
        local in_popup = L.draw_branch_popup(modal_x, modal_y, modal_w, modal_h,
            body_alpha, mx, my, click, dt, now)

        -- Modal close button from the source.
        local close_hit_x = modal_x + modal_w - 35
        local close_hit_y = modal_y + 27
        local close_hot = L.inside(mx, my, close_hit_x, close_hit_y, 20, 20)
        local close_col = close_hot and L.theme.text or L.theme.dim
        local cp_x = close_hit_x + 5
        local cp_y = close_hit_y + 5
        DrawLine(cp_x, cp_y, cp_x + 10, cp_y + 10,
            close_col[1], close_col[2], close_col[3], body_alpha, 2)
        DrawLine(cp_x, cp_y + 10, cp_x + 10, cp_y,
            close_col[1], close_col[2], close_col[3], body_alpha, 2)

        if click and close_hot and not L.inject.active and not L.modal.closing then
            L.modal_close(now)
            return
        end

        if click and not L.inject.active and not L.modal.closing then
            local in_card = L.inside(mx, my, modal_x, modal_y, modal_w, modal_h)
            if not in_card and not in_popup then
                L.modal_close(now)
            end
        end
    end

    function L.prepare_product_image()
        local source = _G.FALLEN_LOADER_PRODUCT_PAGE_URL
        if _G.FALLEN_LOADER_PRODUCT_IMAGE_SOURCE ~= source then
            _G.FALLEN_LOADER_PRODUCT_IMAGE = nil
            _G.FALLEN_LOADER_PRODUCT_IMAGE_SOURCE = source
        end

        _G.FALLEN_LOADER_PRODUCT_IMAGE_URL = FALLEN_LOADER_RESOLVE_IMAGE_URL(source) or source

        if not _G.FALLEN_LOADER_PRODUCT_IMAGE and type(LoadImage) == "function" then
            pcall(function()
                _G.FALLEN_LOADER_PRODUCT_IMAGE = LoadImage(_G.FALLEN_LOADER_PRODUCT_IMAGE_URL)
            end)
        end
    end

    function L.prepare_header_logo()
        local source = _G.FALLEN_LOADER_HEADER_LOGO_PAGE_URL
        if _G.FALLEN_LOADER_HEADER_LOGO_IMAGE_SOURCE ~= source then
            _G.FALLEN_LOADER_HEADER_LOGO_IMAGE = nil
            _G.FALLEN_LOADER_HEADER_LOGO_IMAGE_SOURCE = source
        end

        _G.FALLEN_LOADER_HEADER_LOGO_IMAGE_URL = FALLEN_LOADER_RESOLVE_IMAGE_URL(source) or source

        if not _G.FALLEN_LOADER_HEADER_LOGO_IMAGE and type(LoadImage) == "function" then
            pcall(function()
                _G.FALLEN_LOADER_HEADER_LOGO_IMAGE = LoadImage(_G.FALLEN_LOADER_HEADER_LOGO_IMAGE_URL)
            end)
        end
    end

    L.prepare_product_image()
    L.prepare_header_logo()

    hooks.on_render(function()
        if L.hidden then return end

        local now = tick()
        local dt = now - L.last_time
        L.last_time = now
        if dt < 0 then dt = 0 end
        if dt > 0.05 then dt = 0.05 end
        if dt < 0.0001 then dt = 0.0001 end
        L.time_sec = L.time_sec + dt

        L.tick_boot(dt)
        L.tick_modal(now, dt)

        if L.exit_done then
            L.hidden = true
            if L.launch_success and _G.FallenSurvivalLoaded == true then
                _G.FallenLua_Menu = _G.FallenLua_Menu or {}
                _G.FallenLua_Menu.visible = true
                _G.FallenMenuReady = true
            end
            return
        end

        local screen = ScreenSize()
        if not screen then return end
        local sw = tonumber(screen.Width) or 1920
        local sh = tonumber(screen.Height) or 1080

        if L.cx == nil or L.cy == nil then
            L.cx = sw * 0.5
            L.cy = sh * 0.5
        end

        local mx, my = L.mouse_pos()
        local lmb = L.lmb_down()
        local click = lmb and not L.prev_lmb
        local release = (not lmb) and L.prev_lmb
        L.prev_lmb = lmb

        local draw_w = L.win_w
        local draw_h = L.win_h
        local x = L.cx - draw_w * 0.5
        local y = L.cy - draw_h * 0.5

        -- Source window dragging is disabled while the modal is open.
        if L.phase == "Ready" and not L.modal.open and not L.modal.closing then
            local close_zone = L.inside(mx, my, x + 500 - 70, y, 70, 55)
            local top_hot = L.inside(mx, my, x, y, 500, 70) and not close_zone
            if click and top_hot then
                L.drag = true
                L.drag_off_x = mx - L.cx
                L.drag_off_y = my - L.cy
            end
        end

        if L.drag and lmb then
            L.cx = L.clamp(mx - L.drag_off_x, 250, math.max(250, sw - 250))
            L.cy = L.clamp(my - L.drag_off_y, 200, math.max(200, sh - 200))
        end
        if release or not lmb then
            L.drag = false
        end

        x = L.cx - draw_w * 0.5
        y = L.cy - draw_h * 0.5

        local wa = L.window_alpha
        L.rounded_fill(x, y, draw_w, draw_h, 15, L.theme.bg, wa)

        if (L.phase == "Splash" or L.phase == "Expanding") and L.loader_alpha > 0.01 then
            L.draw_spinner(L.cx, L.cy, wa * L.loader_alpha)
            return
        end

        if L.phase == "Ready" or L.phase == "Exiting" then
            -- Ready always uses the final source size. During exit the same
            -- dashboard/modal remains visible while the whole window alpha fades.
            local full_x = L.cx - 250
            local full_y = L.cy - 200
            if draw_w ~= 500 or draw_h ~= 400 then
                full_x = x
                full_y = y
            end

            local content_a = L.content_alpha * wa
            if L.phase == "Exiting" then
                content_a = math.max(L.content_alpha, wa) * wa
            end

            L.draw_dashboard(full_x, full_y, content_a, mx, my, click, dt, now)
            L.draw_modal(full_x, full_y, wa, mx, my, click, dt, now)
        end
    end)
end -- loader local-state scope


print("[Fallen loader] ready | adaptive fast preload | max 12 inflight | no blur")


-- Fallen toast renderer
hooks.on_render(function()
    pcall(draw_fallen_toasts)
end)

-- =========================================================
-- Secret crosshair
-- =========================================================
function FALLEN_SECRET_CROSSHAIR_COLOR()
    local r, g, b =
        hsv_to_rgb(
            tonumber(S.secret_crosshair_h) or 0,
            tonumber(S.secret_crosshair_s) or 0,
            tonumber(S.secret_crosshair_v) or 1
        )

    return {
        r,
        g,
        b,
        clamp(
            (tonumber(S.secret_crosshair_alpha) or 100) / 100,
            0,
            1
        ),
    }
end

function FALLEN_SECRET_CROSSHAIR_STYLE_STEP()
    local now = tick()

    if A.secret_crosshair_style_last_t == nil then
        A.secret_crosshair_style_last_t = now
    end

    local dt =
        clamp(
            now - A.secret_crosshair_style_last_t,
            0,
            0.05
        )

    A.secret_crosshair_style_last_t = now

    local target =
        A.secret_crosshair_style_open
        and 1
        or 0

    local speed =
        target > (A.secret_crosshair_style_anim or 0)
        and 16
        or 12

    A.secret_crosshair_style_anim =
        exp_chase(
            A.secret_crosshair_style_anim or 0,
            target,
            speed,
            dt
        )

    if math.abs(
        (A.secret_crosshair_style_anim or 0)
        - target
    ) < 0.0015
    then
        A.secret_crosshair_style_anim = target
    end

    return
        clamp(
            A.secret_crosshair_style_anim or 0,
            0,
            1
        )
end

function FALLEN_DRAW_SECRET_CROSSHAIR_STYLE_DROPDOWN(
    mx,
    my,
    clicked,
    x,
    y,
    w
)
    local anim =
        FALLEN_SECRET_CROSSHAIR_STYLE_STEP()

    if anim <= 0.004
        and not A.secret_crosshair_style_open
    then
        return false
    end

    local options = {
        "Sharp",
        "Rounded",
    }

    local item_h = 27
    local full_h = #options * item_h
    local visible_h = full_h * ease_out_cubic(anim)
    local panel_h = math.max(2, visible_h)

    FALLEN_POPUP_GLOW(
        x,
        y,
        w,
        panel_h,
        7,
        0.9
    )

    rounded_fill(
        x,
        y,
        w,
        panel_h,
        7,
        C.group_box_bg
    )

    local panel_hot =
        hover(
            mx,
            my,
            x,
            y,
            w,
            panel_h
        )

    for i, option in ipairs(options) do
        local iy = y + (i - 1) * item_h

        local reveal =
            clamp(
                (visible_h - (i - 1) * item_h) / item_h,
                0,
                1
            )

        if reveal > 0.12 then
            local item_hot =
                reveal > 0.92
                and hover(
                    mx,
                    my,
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4
                )

            if item_hot then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    w - 8,
                    item_h - 4,
                    5,
                    C.frame_active
                )
            end

            local selected =
                tostring(
                    S.secret_crosshair_style
                        or "Sharp"
                ) == option

            if selected then
                rounded_fill(
                    x + 4,
                    iy + 2,
                    3,
                    item_h - 4,
                    1,
                    C.accent
                )
            end

            text(
                x + 12,
                iy + 8,
                option,
                FALLEN_HOVER_TEXT(
                    "secret_crosshair_style:" .. tostring(option),
                    item_hot,
                    selected
                        and C.text
                        or C.text_dim
                )
            )

            if clicked
                and item_hot
                and A.secret_crosshair_style_open
            then
                S.secret_crosshair_style = option
                A.secret_crosshair_style_open = false
                return true
            end
        end
    end

    return panel_hot
end

hooks.on_render(function()
    if S.secret_crosshair ~= true then
        return
    end

    local dims = nil
    pcall(function()
        dims = ScreenSize()
    end)

    local sw =
        dims
        and tonumber(dims.Width or dims.X)
        or 1920

    local sh =
        dims
        and tonumber(dims.Height or dims.Y)
        or 1080

    local cx = math.floor(sw * 0.5)
    local cy = math.floor(sh * 0.5)

    local size =
        clamp(
            math.floor(
                tonumber(S.secret_crosshair_size) or 16
            ),
            8,
            40
        )

    local style =
        tostring(
            S.secret_crosshair_style
                or "Sharp"
        )

    local col =
        FALLEN_SECRET_CROSSHAIR_COLOR()

    local now = tick()
    if A.secret_crosshair_render_last_t == nil then
        A.secret_crosshair_render_last_t = now
    end

    local dt =
        clamp(
            now - A.secret_crosshair_render_last_t,
            0,
            0.05
        )

    A.secret_crosshair_render_last_t = now

    local ang =
        tonumber(A.secret_crosshair_angle) or 0

    local rot_speed = math.rad(95)

    if S.secret_crosshair_rotate == true then
        ang = ang + rot_speed * dt
        if ang > math.pi * 2 then
            ang = ang - math.pi * 2
        end
    else
        while ang > math.pi do
            ang = ang - math.pi * 2
        end
        while ang < -math.pi do
            ang = ang + math.pi * 2
        end

        ang =
            exp_chase(
                ang,
                0,
                12,
                dt
            )

        if math.abs(ang) < 0.0008 then
            ang = 0
        end
    end

    A.secret_crosshair_angle = ang

    local extent = size
    local thick = 3
    local cap_r = 2

    local ca = math.cos(ang)
    local sa = math.sin(ang)

    local function rot(x, y)
        return
            cx + x * ca - y * sa,
            cy + x * sa + y * ca
    end

    local function draw_seg(x1, y1, x2, y2)
        local ax, ay = rot(x1, y1)
        local bx, by = rot(x2, y2)

        DrawLine(
            ax,
            ay,
            bx,
            by,
            col[1],
            col[2],
            col[3],
            col[4] or 1,
            thick
        )
    end

    local function draw_cap(x, y)
        local px, py = rot(x, y)

        if type(DrawCircleFilled) == "function" then
            DrawCircleFilled(
                px,
                py,
                cap_r,
                col[1],
                col[2],
                col[3],
                col[4] or 1
            )
        else
            DrawBoxFilled(
                px - cap_r,
                py - cap_r,
                px + cap_r,
                py + cap_r,
                col[1],
                col[2],
                col[3],
                col[4] or 1
            )
        end
    end

    -- Shared homunculus geometry.
    -- top horizontal:    (-extent,-extent) -> (0,-extent)
    -- center vertical:   (0,-extent)       -> (0, extent)
    -- middle horizontal: (-extent,0)       -> (extent,0)
    -- left vertical:     (-extent,0)       -> (-extent, extent)
    -- right vertical:    (extent,-extent)  -> (extent,0)
    -- bottom horizontal: (0, extent)       -> (extent, extent)
    draw_seg(-extent, -extent, 0, -extent)
    draw_seg(0, -extent, 0, extent)
    draw_seg(-extent, 0, extent, 0)
    draw_seg(-extent, 0, -extent, extent)
    draw_seg(extent, -extent, extent, 0)
    draw_seg(0, extent, extent, extent)

    if style == "Rounded" then
        -- Only exposed outer terminals get rounded caps.
        draw_cap(-extent, -extent) -- top-left
        draw_cap(0, -extent)       -- top-center
        draw_cap(extent, -extent)  -- top-right
        draw_cap(-extent, extent)  -- bottom-left
        draw_cap(0, extent)        -- bottom-center
        draw_cap(extent, extent)   -- bottom-right
    end
end)

-- =========================================================
-- 3D World Rain
-- =========================================================
-- World-space rain with real geometry collision + visibility occlusion.
-- The API has no Workspace:Raycast, so we build a lightweight cache of
-- collidable BaseParts and perform our own ray-vs-oriented-box tests.
-- This fixes both old issues:
--   * rain no longer renders through walls;
--   * impact splashes land on the actual surface below each drop instead of
--     on a flat plane derived from the local HumanoidRootPart.
-- Keep world weather visually behind the custom menu. The menu can be
-- translucent (Glass), so normal draw order alone is not enough: projected
-- weather strokes are clipped against the live menu rectangle.
function FALLEN_WORLD_RAIN_GRID_KEY(ix, iz)
    return tostring(ix) .. ":" .. tostring(iz)
end

-- Exact segment/ray hit against a rotated BasePart box. The rotation matrix
-- returned by :get_rotation() is row-major; transpose transforms world-space
-- ray data into the part's local box space.
function FALLEN_WORLD_RAIN_RAY_OBB(ox, oy, oz, dx, dy, dz, max_dist, p)
    if not p then return nil end

    local rx = ox - p.x
    local ry = oy - p.y
    local rz = oz - p.z

    local lox = p.m1 * rx + p.m4 * ry + p.m7 * rz
    local loy = p.m2 * rx + p.m5 * ry + p.m8 * rz
    local loz = p.m3 * rx + p.m6 * ry + p.m9 * rz

    local ldx = p.m1 * dx + p.m4 * dy + p.m7 * dz
    local ldy = p.m2 * dx + p.m5 * dy + p.m8 * dz
    local ldz = p.m3 * dx + p.m6 * dy + p.m9 * dz

    local tmin = 0
    local tmax = max_dist
    local eps = 0.000001

    if math.abs(ldx) < eps then
        if lox < -p.hx or lox > p.hx then return nil end
    else
        local t1 = (-p.hx - lox) / ldx
        local t2 = ( p.hx - lox) / ldx
        if t1 > t2 then t1, t2 = t2, t1 end
        if t1 > tmin then tmin = t1 end
        if t2 < tmax then tmax = t2 end
        if tmin > tmax then return nil end
    end

    if math.abs(ldy) < eps then
        if loy < -p.hy or loy > p.hy then return nil end
    else
        local t1 = (-p.hy - loy) / ldy
        local t2 = ( p.hy - loy) / ldy
        if t1 > t2 then t1, t2 = t2, t1 end
        if t1 > tmin then tmin = t1 end
        if t2 < tmax then tmax = t2 end
        if tmin > tmax then return nil end
    end

    if math.abs(ldz) < eps then
        if loz < -p.hz or loz > p.hz then return nil end
    else
        local t1 = (-p.hz - loz) / ldz
        local t2 = ( p.hz - loz) / ldz
        if t1 > t2 then t1, t2 = t2, t1 end
        if t1 > tmin then tmin = t1 end
        if t2 < tmax then tmax = t2 end
        if tmin > tmax then return nil end
    end

    if tmax < 0 or tmin > max_dist then
        return nil
    end

    if tmin < 0 then
        return 0
    end

    return tmin
end

-- Raycast through the cached part grid. Direction must be normalized.
function FALLEN_WORLD_RAIN_RAYCAST_GRID(ox, oy, oz, dx, dy, dz, max_dist)
    local geo = A.world_rain_geo
    if type(geo) ~= "table" or type(geo.grid) ~= "table" then
        return nil, nil
    end

    max_dist = tonumber(max_dist) or 0
    if max_dist <= 0 then return nil, nil end

    local cell = tonumber(geo.cell) or 36
    local cx = math.floor(ox / cell)
    local cz = math.floor(oz / cell)
    local ex = ox + dx * max_dist
    local ez = oz + dz * max_dist
    local end_cx = math.floor(ex / cell)
    local end_cz = math.floor(ez / cell)

    local step_x = dx > 0 and 1 or (dx < 0 and -1 or 0)
    local step_z = dz > 0 and 1 or (dz < 0 and -1 or 0)

    local inf = 1e30
    local t_delta_x = step_x ~= 0 and (cell / math.abs(dx)) or inf
    local t_delta_z = step_z ~= 0 and (cell / math.abs(dz)) or inf

    local next_x = step_x > 0 and ((cx + 1) * cell) or (cx * cell)
    local next_z = step_z > 0 and ((cz + 1) * cell) or (cz * cell)

    local t_max_x = step_x ~= 0 and ((next_x - ox) / dx) or inf
    local t_max_z = step_z ~= 0 and ((next_z - oz) / dz) or inf

    if t_max_x < 0 then t_max_x = 0 end
    if t_max_z < 0 then t_max_z = 0 end

    geo.ray_serial = (tonumber(geo.ray_serial) or 0) + 1
    if geo.ray_serial > 2000000000 then geo.ray_serial = 1 end
    local mark = geo.ray_serial

    local best_t = nil
    local best_part = nil
    local guard = 0

    while guard < 1024 do
        guard = guard + 1

        local bucket = geo.grid[FALLEN_WORLD_RAIN_GRID_KEY(cx, cz)]
        if type(bucket) == "table" then
            for _, index in ipairs(bucket) do
                local p = geo.parts[index]
                if p and p.mark ~= mark then
                    p.mark = mark
                    local hit = FALLEN_WORLD_RAIN_RAY_OBB(
                        ox, oy, oz,
                        dx, dy, dz,
                        best_t or max_dist,
                        p
                    )

                    if hit and hit >= 0
                        and hit <= max_dist
                        and (best_t == nil or hit < best_t)
                    then
                        best_t = hit
                        best_part = p
                    end
                end
            end
        end

        if best_t then
            local next_boundary = math.min(t_max_x, t_max_z)
            if best_t <= next_boundary + 0.001 then
                break
            end
        end

        if cx == end_cx and cz == end_cz then
            break
        end

        if t_max_x < t_max_z then
            if t_max_x > max_dist then break end
            cx = cx + step_x
            t_max_x = t_max_x + t_delta_x
        else
            if t_max_z > max_dist then break end
            cz = cz + step_z
            t_max_z = t_max_z + t_delta_z
        end
    end

    return best_t, best_part
end

-- =========================================================
-- 3D World Thunderstorm
-- =========================================================
-- Visual-only thunder built on top of the World Rain projection/masking layer.
-- Strikes are generated as jagged world-space paths with short branches and a
-- cool-white screen flash.  Everything is clipped behind the open custom menu.
-- =========================================================
-- Misc FPS FastFlags
--
-- The user bundle is kept by ORIGINAL Roblox flag name below.
-- This API exposes FFlag-style globals only when a matching memory.offsets
-- entry exists. Prefixes (FFlag/DFInt/etc.) are stripped when resolving the
-- runtime offset. Unknown flags are skipped instead of writing a guessed addr.
-- FString globals are deliberately not raw-written because this API does not
-- document the in-memory string layout for those globals.
-- =========================================================

function FALLEN_MISC_FPS_FLAG_SPECS()
    return {
        {
            name = "FFlagHandleAltEnterFullscreenManually",
            kind = "bool",
            value = false,
        },
        {
            name = "FLogNetwork",
            kind = "i32",
            value = 7,
        },
        {
            name = "DFIntTaskSchedulerTargetFps",
            kind = "f32",
            value = 360,
        },
        {
            name = "FFlagDebugForceFutureIsBrightPhase3",
            kind = "bool",
            value = true,
        },
        {
            name = "FFlagDisableNewIGMinDUA",
            kind = "bool",
            value = true,
        },
        {
            name = "FFlagFixGraphicsQuality",
            kind = "bool",
            value = true,
        },
        {
            name = "FStringPartTexturePackTablePre2022",
            kind = "string",
            value = "",
        },
        {
            name = "FStringTerrainMaterialTable2022",
            kind = "string",
            value = "",
        },
        {
            name = "FStringTerrainMaterialTablePre2022",
            kind = "string",
            value = "",
        },
        {
            name = "FStringPartTexturePackTable2022",
            kind = "string",
            value = "",
        },
        {
            name = "FIntDebugForceMSAASamples",
            kind = "i32",
            value = 1,
        },
        {
            name = "DFFlagTextureQualityOverrideEnabled",
            kind = "bool",
            value = true,
        },
        {
            name = "DFIntTextureQualityOverride",
            kind = "i32",
            value = 0,
        },
        {
            name = "FIntRenderShadowIntensity",
            kind = "i32",
            value = 0,
        },
        {
            name = "DFIntDebugFRMQualityLevelOverride",
            kind = "i32",
            value = 1,
        },
        {
            name = "DFIntCSGLevelOfDetailSwitchingDistance",
            kind = "i32",
            value = 100,
        },
        {
            name = "DFIntCSGLevelOfDetailSwitchingDistanceL12",
            kind = "i32",
            value = 200,
        },
        {
            name = "DFIntCSGLevelOfDetailSwitchingDistanceL23",
            kind = "i32",
            value = 400,
        },
        {
            name = "DFIntCSGLevelOfDetailSwitchingDistanceL34",
            kind = "i32",
            value = 800,
        },
        {
            name = "DFFlagDebugPauseVoxelizer",
            kind = "bool",
            value = true,
        },
        {
            name = "FIntFRMMinGrassDistance",
            kind = "f32",
            value = 0,
        },
        {
            name = "FIntFRMMaxGrassDistance",
            kind = "f32",
            value = 0,
        },
        {
            name = "FIntRenderGrassDetailStrands",
            kind = "i32",
            value = 0,
        },
        {
            name = "FIntRenderGrassHeightScaler",
            kind = "i32",
            value = 0,
        },
        {
            name = "FIntTerrainArraySliceSize",
            kind = "i32",
            value = 0,
        },
    }
end


function FALLEN_MISC_FPS_STRIPPED_NAME(
    name
)
    name =
        tostring(
            name or ""
        )

    local prefixes = {
        "DFFlag",
        "DFInt",
        "FFlag",
        "FInt",
        "FString",
        "FLog",
    }

    for _, prefix in ipairs(prefixes) do
        if string.sub(
            name,
            1,
            #prefix
        ) == prefix
        then
            return
                string.sub(
                    name,
                    #prefix + 1
                )
        end
    end

    return name
end


function FALLEN_MISC_FPS_RESOLVE_OFFSET(
    flag_name
)
    if not memory
        or type(memory.offsets) ~= "table"
    then
        return nil, nil
    end

    local full =
        tostring(
            flag_name or ""
        )

    local stripped =
        FALLEN_MISC_FPS_STRIPPED_NAME(
            full
        )

    local off =
        memory.offsets[full]

    if off ~= nil then
        return off, full
    end

    off =
        memory.offsets[stripped]

    if off ~= nil then
        return off, stripped
    end

    return nil, nil
end


function FALLEN_MISC_FPS_READ_VALUE(
    addr,
    kind
)
    if not memory
        or not addr
    then
        return nil
    end

    local value = nil

    if kind == "bool"
        and type(memory.read_bool) == "function"
    then
        pcall(function()
            value =
                memory.read_bool(
                    addr
                )
        end)

    elseif kind == "f32"
        and type(memory.read_f32) == "function"
    then
        pcall(function()
            value =
                memory.read_f32(
                    addr
                )
        end)

    elseif kind == "i32"
        and type(memory.read_i32) == "function"
    then
        pcall(function()
            value =
                memory.read_i32(
                    addr
                )
        end)
    end

    return value
end


function FALLEN_MISC_FPS_WRITE_VALUE(
    addr,
    kind,
    value
)
    if not memory
        or not addr
    then
        return false
    end

    local wrote = false

    if kind == "bool"
        and type(memory.write_bool) == "function"
    then
        pcall(function()
            wrote =
                memory.write_bool(
                    addr,
                    value == true
                )
                ~= false
        end)

    elseif kind == "f32"
        and type(memory.write_f32) == "function"
    then
        pcall(function()
            wrote =
                memory.write_f32(
                    addr,
                    tonumber(value) or 0
                )
                ~= false
        end)

    elseif kind == "i32"
        and type(memory.write_i32) == "function"
    then
        pcall(function()
            wrote =
                memory.write_i32(
                    addr,
                    math.floor(
                        tonumber(value) or 0
                    )
                )
                ~= false
        end)
    end

    return wrote
end


function FALLEN_MISC_FPS_ENABLE()
    if not memory
        or type(memory.module_base) ~= "function"
    then
        return false
    end

    local base = nil

    pcall(function()
        base =
            memory.module_base()
    end)

    if not base
        or base == 0
    then
        return false
    end

    A.misc_fps_original =
        A.misc_fps_original
        or {}

    A.misc_fps_applied =
        {}

    local changed =
        0

    for _, spec in ipairs(
        FALLEN_MISC_FPS_FLAG_SPECS()
    ) do
        -- FString globals need a documented string-object layout before they
        -- can be modified safely in-process. Keep them in the bundle but skip.
        if spec.kind ~= "string" then
            local off, resolved_key =
                FALLEN_MISC_FPS_RESOLVE_OFFSET(
                    spec.name
                )

            if off ~= nil then
                local addr =
                    base + off

                local write_kind =
                    spec.kind

                local original = nil

                if spec.name == "DFIntTaskSchedulerTargetFps"
                    or spec.name == "FIntFRMMinGrassDistance"
                    or spec.name == "FIntFRMMaxGrassDistance"
                then
                    local orig_i32 = FALLEN_MISC_FPS_READ_VALUE(addr, "i32")
                    if orig_i32 ~= nil and orig_i32 >= -1 and orig_i32 <= 100000 then
                        write_kind = "i32"
                        original = orig_i32
                    else
                        local orig_f32 = FALLEN_MISC_FPS_READ_VALUE(addr, "f32")
                        if orig_f32 ~= nil and orig_f32 >= -1 and orig_f32 <= 10000 then
                            write_kind = "f32"
                            original = orig_f32
                        end
                    end
                else
                    original =
                        FALLEN_MISC_FPS_READ_VALUE(
                            addr,
                            write_kind
                        )
                end

                if original ~= nil then
                    if A.misc_fps_original[spec.name] == nil then
                        A.misc_fps_original[spec.name] = {
                            addr = addr,
                            kind = write_kind,
                            value = original,
                            key = resolved_key,
                        }
                    end

                    if FALLEN_MISC_FPS_WRITE_VALUE(
                        addr,
                        write_kind,
                        spec.value
                    )
                    then
                        A.misc_fps_applied[spec.name] =
                            true

                        changed =
                            changed + 1
                    end
                end
            end
        end
    end

    return
        changed > 0
end


function FALLEN_MISC_FPS_DISABLE()
    local originals =
        A.misc_fps_original

    if type(originals) ~= "table" then
        return false
    end

    local restored =
        0

    for _, info in pairs(originals) do
        if info
            and info.addr
            and info.kind
            and info.value ~= nil
        then
            if FALLEN_MISC_FPS_WRITE_VALUE(
                info.addr,
                info.kind,
                info.value
            )
            then
                restored =
                    restored + 1
            end
        end
    end

    A.misc_fps_original =
        {}

    A.misc_fps_applied =
        {}

    return
        restored > 0
end


function FALLEN_MISC_FPS_TICK()
    local desired =
        S.misc_fps_enabled == true

    if A.misc_fps_last_state == desired then
        return
    end

    A.misc_fps_last_state =
        desired

    if desired then
        FALLEN_MISC_FPS_ENABLE()
    else
        FALLEN_MISC_FPS_DISABLE()
    end
end


hooks.on_render(function()
    if _G.FallenMenuReady ~= true then
        return
    end

    pcall(
        FALLEN_MISC_FPS_TICK
    )
end)


-- =========================================================
-- Secret Desync bridge
-- =========================================================
function FALLEN_SECRET_DESYNC_FIND_MODULE()
    if A.secret_desync_module then
        return
            A.secret_desync_module
    end

    local found = nil

    -- The host exposes Silent Aim as cheat.silent_aim, so try the matching
    -- built-in Desync module names first.
    if cheat then
        local direct = {
            "desync",
            "Desync",
            "desyncer",
            "desync_module",
        }

        for _, key in ipairs(direct) do
            local ok, value =
                pcall(function()
                    return cheat[key]
                end)

            if ok
                and value ~= nil
            then
                found = value
                break
            end
        end

        -- Build-independent fallback: find any cheat field containing
        -- "desync" in its name.
        if not found then
            pcall(function()
                for key, value in pairs(cheat) do
                    local name =
                        string.lower(
                            tostring(key)
                        )

                    if string.find(
                        name,
                        "desync",
                        1,
                        true
                    ) then
                        found = value
                        break
                    end
                end
            end)
        end
    end

    -- A few builds may expose the module globally instead of under cheat.
    if not found then
        local globals = {
            "desync",
            "Desync",
            "DESYNC",
        }

        for _, key in ipairs(globals) do
            local ok, value =
                pcall(function()
                    return _G[key]
                end)

            if ok
                and value ~= nil
            then
                found = value
                break
            end
        end
    end

    if found then
        A.secret_desync_module =
            found
    end

    return found
end

function FALLEN_SECRET_DESYNC_APPLY(
    module,
    enabled
)
    if module == nil then
        return false
    end

    -- Some hosts expose the feature itself as a callback.
    if type(module) == "function" then
        local ok =
            pcall(
                module,
                enabled
            )

        return ok == true
    end

    local applied = false

    -- Most likely layout: cheat.desync.enabled
    pcall(function()
        module.enabled =
            enabled

        applied = true
    end)

    if applied then
        return true
    end

    pcall(function()
        module.Enabled =
            enabled

        applied = true
    end)

    if applied then
        return true
    end

    local setters = {
        "set_enabled",
        "SetEnabled",
        "setEnabled",
        "set_active",
        "SetActive",
    }

    for _, method in ipairs(setters) do
        local worked = false

        pcall(function()
            if type(module[method]) == "function" then
                module[method](
                    module,
                    enabled
                )

                worked = true
            end
        end)

        if worked then
            return true
        end
    end

    return false
end

function FALLEN_SECRET_DESYNC_TICK()
    local desired =
        A.secret_unlocked == true
        and S.secret_enabled == true
        and S.secret_desync_enabled == true

    if A.secret_desync_last_state ~= desired then
        local applied =
            FALLEN_CHEAT_SET_FEATURE(
                "desync",
                desired
            )

        if not applied then
            local module =
                FALLEN_SECRET_DESYNC_FIND_MODULE()

            if module then
                FALLEN_SECRET_DESYNC_APPLY(
                    module,
                    desired
                )
            end
        end
    end

    A.secret_desync_last_state =
        desired
end

hooks.on_render(function()
    pcall(
        FALLEN_SECRET_DESYNC_TICK
    )
end)
