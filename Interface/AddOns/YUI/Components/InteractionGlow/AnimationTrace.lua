local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local Security = YUI.API.Security
local L = YUI.Locale:Get("InteractionGlow")
local Now = GetTimePreciseSec or GetTime
local WAIT_SECONDS, SAMPLE_SECONDS, SAMPLE_INTERVAL = 10, 24, 1 / 30
local WORLD_COMPARISON_SECONDS = 8
local LARGE_FRAME_SECONDS, POSITION_STEP, PROGRESS_STEP = 0.04, 2, 0.18
local PEAK_WINDOW, REAPPEAR_SECONDS, MAX_FRAME_PEAKS = 0.25, 0.25, 8
local EVENTS_PER_KIND = 12
local driver, timeout, active, lastReport
local Start

local function Read(method, object)
    if method then
        local ok, a, b = pcall(method, object)
        if ok then return a, b end
    end
end

local function Number(value)
    return value and ("%.3f"):format(value) or "?"
end

local function Say(message)
    if YUI.Print then YUI:Print(message) else print(message) end
end

local function ShowReport()
    if lastReport and YUI.Settings and YUI.Settings.ShowCopyPopup then
        YUI.Settings:ShowCopyPopup(L["trace.title"], lastReport, { multiline = true })
    else
        Say(L["trace.ready"])
    end
end

local function Note(trace, kind, format, ...)
    local count = (trace.counts[kind] or 0) + 1
    trace.counts[kind] = count
    local slots = trace.slots[kind]
    if not slots then slots = {}; trace.slots[kind] = slots end
    local slot = (count - 1) % EVENTS_PER_KIND + 1
    local row = slots[slot] or #trace.rows + 1
    slots[slot] = row
    trace.rows[row] = ("%06.3f %s %s"):format(trace.at or 0, kind, format:format(...))
end

local function ReadLayout(trace, view)
    local frame = view.frame
    local x, y, scale
    local alpha = view.alpha
    if trace.source == "preview" then
        x, y = Read(frame.GetCenter, frame)
        x, y = Security.SafeNumber(x), Security.SafeNumber(y)
        scale = Security.SafeNumber(Read(frame.GetEffectiveScale, frame))
        if x and y and scale then x, y = x * scale, y * scale end
        alpha = Security.SafeNumber(Read(frame.GetAlpha, frame))
    end
    local mask = view.playerMask
    local maskWrites = mask and mask.writes or 0
    local anchorWrites = view.anchorWrites or 0
    local maskState = "off"
    if view.protectCharacter then
        if not mask then maskState = "unavailable"
        elseif mask.failed then maskState = "failed"
        elseif mask.applied then maskState = "applied"
        else maskState = "inactive" end
    end
    local previous = trace.layout
    if previous then
        if x and y and previous.x and previous.y and (math.abs(x - previous.x) >= POSITION_STEP
            or math.abs(y - previous.y) >= POSITION_STEP) then
            Note(trace, "anchor", "dx=%.3f dy=%.3f", x - previous.x, y - previous.y)
        end
        if scale and previous.scale and math.abs(scale - previous.scale) > 0.01 then
            Note(trace, "scale", "%.3f -> %.3f", previous.scale, scale)
        end
        if alpha and previous.alpha and math.abs(alpha - previous.alpha) > 0.08 then
            Note(trace, "frame-alpha", "%.3f -> %.3f", previous.alpha, alpha)
        end
        if previous.mask ~= maskState then Note(trace, "mask", "%s -> %s", previous.mask, maskState) end
        if previous.maskWrites ~= maskWrites then
            Note(trace, "mask-geometry", "writes=%d width=%s height=%s offset_y=%s", maskWrites - previous.maskWrites,
                Number(mask and mask.width), Number(mask and mask.height), Number(mask and mask.y))
        end
        if previous.anchorWrites ~= anchorWrites then
            Note(trace, "anchor-bind", "writes=%d", anchorWrites - previous.anchorWrites)
        end
    else
        previous = {}
        trace.layout = previous
        Note(trace, "layout", "x=%s y=%s scale=%s alpha=%s mask=%s", Number(x), Number(y), Number(scale), Number(alpha), maskState)
    end
    previous.x, previous.y, previous.scale, previous.alpha = x, y, scale, alpha
    previous.mask, previous.maskWrites, previous.anchorWrites = maskState, maskWrites, anchorWrites
end

local function ReadGroups(trace, style)
    -- World animation groups can inherit query restrictions from the anchor.
    local preview = trace.source == "preview"
    for index, entry in ipairs(style.groups) do
        local progress, elapsed, direction, playing, duration
        local sample = trace.groups[index]
        if preview then
            local group = entry.group
            progress = Security.SafeNumber(Read(group.GetProgress, group))
            elapsed = Security.SafeNumber(Read(group.GetElapsed, group))
            direction = Security.SafeString(Read(group.GetLoopState, group))
            playing = Security.SafeBoolean(Read(group.IsPlaying, group))
            if not sample then duration = Security.SafeNumber(Read(group.GetDuration, group)) end
        end
        local starts, stops = entry.starts or 0, entry.stops or 0
        if not sample then
            sample = {
                duration = duration,
                mode = entry.looping, offset = entry.offset, firstStarts = starts, firstStops = stops,
            }
            trace.groups[index] = sample
        else
            if starts ~= sample.starts or stops ~= sample.stops or playing ~= sample.playing then
                Note(trace, "playback", "group=%d start=%d stop=%d playing=%s", index, starts, stops, tostring(playing))
            elseif direction and sample.direction and direction ~= sample.direction then
                Note(trace, "direction", "group=%d %s -> %s progress=%s", index, sample.direction, direction, Number(progress))
            elseif progress and sample.progress and math.abs(progress - sample.progress) >= PROGRESS_STEP then
                local wrap = sample.mode == "REPEAT" and sample.progress >= 0.85 and progress <= 0.15
                Note(trace, wrap and "repeat-wrap" or "phase-step", "group=%d progress=%.3f -> %.3f elapsed=%s -> %s",
                    index, sample.progress, progress, Number(sample.elapsed), Number(elapsed))
            end
        end
        sample.starts, sample.stops, sample.playing = starts, stops, playing
        sample.progress, sample.elapsed, sample.direction = progress, elapsed, direction
    end
end

local function AppendFramePeaks(lines, peaks)
    local ranked = {}
    for _, peak in pairs(peaks) do ranked[#ranked + 1] = peak end
    table.sort(ranked, function(a, b) return a.dt > b.dt or (a.dt == b.dt and a.at < b.at) end)
    local kept = {}
    for _, peak in ipairs(ranked) do
        local separated = true
        for _, other in ipairs(kept) do
            if math.abs(peak.at - other.at) < PEAK_WINDOW then separated = false; break end
        end
        if separated then
            kept[#kept + 1] = peak
            lines[#lines + 1] = ("frame_peak at_s=%.3f ms=%.2f"):format(peak.at, peak.dt * 1000)
            if #kept == MAX_FRAME_PEAKS then break end
        end
    end
end

local function Finish(reason)
    local trace = active
    if not trace then return end
    if reason == "complete" and trace.hiddenAt then reason = "hidden" end
    active = nil
    driver:SetScript("OnUpdate", nil)
    if timeout then timeout:Cancel(); timeout = nil end
    if trace.clock and trace.view then trace.view:EndTwinArcsComparison(true) end
    local version, build = GetBuildInfo()
    local mode = trace.clock and "clock" or (trace.style and trace.style.pulse and "texture-clock" or "native")
    local lines = {
        "interaction-glow-animation-trace/v1",
        ("build=%s.%s source=%s style=%s result=%s"):format(version, build, trace.source, trace.styleId or "?", reason),
        ("driver=%s duration_s=%.3f frames=%d mean_frame_ms=%.2f peak_frame_ms=%.2f peak_at_s=%.3f frames_ge_40ms=%d samples=%d"):format(
            mode, trace.at or 0, trace.frames,
            trace.frameTotal * 1000 / math.max(trace.frames, 1), trace.peak * 1000, trace.peakAt or 0, trace.long, trace.samples),
        "frame_scope=visible",
    }
    if trace.source == "world" then lines[#lines + 1] = "layout=unavailable native_phase=unavailable alpha=target" end
    AppendFramePeaks(lines, trace.framePeaks)
    for index, group in ipairs(trace.groups) do
        lines[#lines + 1] = ("group=%d loop=%s duration_s=%s offset_s=%s starts=%d stops=%d progress=%s elapsed_s=%s"):format(
            index, group.mode, Number(group.duration), Number(group.offset), group.starts - group.firstStarts,
            group.stops - group.firstStops, Number(group.progress), Number(group.elapsed))
    end
    for _, kind in ipairs({ "long-frame", "cadence-gap", "visibility", "anchor", "anchor-bind", "scale", "frame-alpha",
        "mask", "mask-geometry", "playback", "direction", "repeat-wrap", "phase-step", "mark" }) do
        lines[#lines + 1] = ("count %s=%d"):format(kind, trace.counts[kind] or 0)
    end
    table.sort(trace.rows)
    for _, row in ipairs(trace.rows) do lines[#lines + 1] = row end
    local report = table.concat(lines, "\n")
    if trace.automatic and not trace.clock and trace.styleId == "twin-arcs" and reason == "complete" then
        Start(trace.source, true, true, report)
        return
    end
    lastReport = trace.baseline and (trace.baseline .. "\n\n" .. report) or report
    if trace.automatic and reason ~= "replaced" then ShowReport() else Say(L["trace.ready"]) end
end

local function RecordFrame(trace, frameTime)
    trace.frames = trace.frames + 1
    trace.frameTotal = trace.frameTotal + frameTime
    if frameTime > trace.peak then trace.peak, trace.peakAt = frameTime, trace.at end
    local window = math.floor(trace.at / PEAK_WINDOW)
    local peak = trace.framePeaks[window]
    if not peak then
        trace.framePeaks[window] = { at = trace.at, dt = frameTime }
    elseif frameTime > peak.dt then
        peak.at, peak.dt = trace.at, frameTime
    end
    local cadence = trace.cadence or math.min(frameTime, 1 / 60)
    if frameTime >= LARGE_FRAME_SECONDS then
        trace.long = trace.long + 1
        Note(trace, "long-frame", "ms=%.2f", frameTime * 1000)
    elseif trace.frames > 10 and frameTime >= math.max(0.012, cadence * 2.5) then
        Note(trace, "cadence-gap", "ms=%.2f usual_ms=%.2f", frameTime * 1000, cadence * 1000)
    end
    trace.cadence = cadence + (math.min(frameTime, cadence * 1.5) - cadence) * 0.06
end

local function Tick(_, frameTime)
    local trace = active
    local now = Now()
    local source = trace.source
    if source == "auto" then
        local preview = Glow.GetAnimationView("preview")
        source = preview and preview.current and preview.frame:IsVisible() and "preview" or "world"
    end
    local view = Glow.GetAnimationView(source)
    local style = view and view.frame:IsVisible() and view.current
    if not trace.style then
        if not style then return end
        if trace.clock and not view:BeginTwinArcsComparison() then return end
        trace.source = source
        trace.style, trace.styleId, trace.started, trace.view = style, style.id, now, view
        timeout:Cancel()
        local duration = trace.automatic and source == "world" and style.id == "twin-arcs"
            and WORLD_COMPARISON_SECONDS or SAMPLE_SECONDS
        timeout = C_Timer.NewTimer(duration, function() Finish("complete") end)
    end
    trace.at = now - trace.started
    if not style then
        if not trace.hiddenAt then
            trace.hiddenAt = trace.at
            trace.cadence = nil
            Note(trace, "visibility", "hidden")
        elseif trace.at - trace.hiddenAt >= REAPPEAR_SECONDS then
            Finish("hidden")
        end
        return
    end
    if view ~= trace.view or style ~= trace.style then Finish("style-change"); return end
    if trace.hiddenAt then
        Note(trace, "visibility", "visible after %.3f s", trace.at - trace.hiddenAt)
        trace.hiddenAt, trace.nextSample = nil, trace.at
    else
        RecordFrame(trace, frameTime)
    end
    if trace.clock and not view:SampleTwinArcsComparison(trace.at) then Finish("comparison-ended"); return end
    if trace.at >= trace.nextSample then
        trace.nextSample = trace.at + SAMPLE_INTERVAL - 0.001
        trace.samples = trace.samples + 1
        ReadLayout(trace, view)
        ReadGroups(trace, style)
    end
end

Start = function(source, clock, automatic, baseline)
    if active then Finish("replaced") end
    if not driver then driver = CreateFrame("Frame") end
    active = { source = source, clock = clock, automatic = automatic, baseline = baseline,
        frames = 0, frameTotal = 0, peak = 0, long = 0, samples = 0, nextSample = 0,
        rows = {}, slots = {}, counts = {}, groups = {}, framePeaks = {} }
    timeout = C_Timer.NewTimer(WAIT_SECONDS, function()
        Finish(clock and source == "preview" and "no-twin-arcs-preview" or "no-visible-effect")
    end)
    driver:SetScript("OnUpdate", function(frame, elapsed) Tick(frame, elapsed) end)
    if not baseline then Say(L[clock and "trace.compare" or (automatic and "trace.auto" or "trace.started")]) end
end

function Glow:GetAnimationTrace()
    return lastReport
end

if SlashCmdList and not SlashCmdList.YIGTRACE then
    _G.SLASH_YIGTRACE1 = "/yigtrace"
    SlashCmdList.YIGTRACE = function(message)
        local command = message:match("^%s*(%S+)")
        if not command or command == "auto" then
            Start("auto", false, true)
        elseif command == "preview" or command == "world" then
            Start(command)
        elseif command == "compare" then
            Start("preview", true)
        elseif command == "mark" and active then
            Note(active, "mark", "observed")
        elseif command == "stop" and active then
            Finish("stopped")
        elseif command == "copy" and not active and lastReport then
            ShowReport()
        else
            Say(L["trace.help"])
        end
    end
end
