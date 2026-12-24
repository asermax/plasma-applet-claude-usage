import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // ============================================================
    // Properties
    // ============================================================

    // Claude
    property var usageData: null
    property string lastError: ""
    property bool claudeAvailable: false

    // GLM
    property var glmUsageData: null
    property string glmError: ""

    // Codex (OpenAI)
    property var codexUsageData: null
    property string codexError: ""
    property bool codexAvailable: false

    // Antigravity (agy CLI)
    property var antigravityUsageData: null
    property string antigravityError: ""
    property bool antigravityAvailable: false

    // Vercel Token Pass (AI Gateway)
    property var vercelUsageData: null
    property string vercelError: ""

    // Shared
    // Per service, so a slow CLI does not clear the flag for a request that is still running
    property bool claudeLoading: false
    property bool glmLoading: false
    property bool codexLoading: false
    property bool antigravityLoading: false
    property bool vercelLoading: false
    readonly property bool isLoading: claudeLoading || glmLoading || codexLoading || antigravityLoading || vercelLoading
    property var lastUpdated: null

    // Configuration properties
    property bool cfg_claudeEnabled: plasmoid.configuration.claudeEnabled
    property bool cfg_glmEnabled: plasmoid.configuration.glmEnabled
    property bool cfg_codexEnabled: plasmoid.configuration.codexEnabled
    property bool cfg_antigravityEnabled: plasmoid.configuration.antigravityEnabled
    property bool cfg_vercelEnabled: plasmoid.configuration.vercelEnabled
    property string cfg_glmToken: plasmoid.configuration.glmToken
    property string cfg_vercelToken: plasmoid.configuration.vercelToken
    property int cfg_refreshInterval: plasmoid.configuration.refreshInterval
    property int cfg_warningThreshold: plasmoid.configuration.warningThreshold
    property int cfg_criticalThreshold: plasmoid.configuration.criticalThreshold

    // Derived
    property bool hasClaudeConfig: cfg_claudeEnabled && claudeAvailable
    property bool hasGlmConfig: cfg_glmEnabled && cfg_glmToken !== ""
    property bool hasCodexConfig: cfg_codexEnabled && codexAvailable
    property bool hasAntigravityConfig: cfg_antigravityEnabled && antigravityAvailable
    property bool hasVercelConfig: cfg_vercelEnabled && cfg_vercelToken !== ""
    property bool hasAnyConfig: services.some(service => service.enabled)

    // One entry per provider, in display order. The tray rings, the popup sections and the
    // tooltip are all built from this list, so a new provider only needs its fetch code, its
    // config entries and an entry here. Each window key names an entry of the provider's usage
    // data shaped as { used, resets_in } and picks its label from windowLabels; the first window
    // found drives the ring.
    readonly property var services: [
        {
            name: "Claude",
            title: "Claude",
            letter: "C",
            enabled: hasClaudeConfig,
            loading: claudeLoading,
            error: lastError,
            hasData: usageData != null,
            loadingMessage: "Reading usage from the Claude Code CLI",
            windows: usageWindows(usageData, ["session", "weekly"]),
            extras: [],
        },
        {
            name: "GLM",
            title: "GLM",
            letter: "G",
            enabled: hasGlmConfig,
            loading: glmLoading,
            error: glmError,
            hasData: glmUsageData != null,
            loadingMessage: "Fetching usage from z.ai",
            windows: usageWindows(glmUsageData, ["session", "tools"]),
            extras: [],
        },
        {
            name: "Codex",
            title: "Codex (OpenAI)",
            letter: "O",
            enabled: hasCodexConfig,
            loading: codexLoading,
            error: codexError,
            hasData: codexUsageData != null,
            loadingMessage: "Reading usage from the Codex CLI",
            windows: usageWindows(codexUsageData, ["session", "weekly", "monthly"]),
            extras: codexCreditsExtras(codexUsageData),
        },
        {
            name: "Antigravity",
            title: "Antigravity",
            letter: "A",
            enabled: hasAntigravityConfig,
            loading: antigravityLoading,
            error: antigravityError,
            hasData: antigravityUsageData != null,
            loadingMessage: "Reading quota from the Antigravity CLI",
            windows: usageWindows(antigravityUsageData, ["session", "weekly"]),
            extras: [],
        },
        {
            name: "Vercel",
            title: "Vercel Token Pass",
            letter: "V",
            enabled: hasVercelConfig,
            loading: vercelLoading,
            error: vercelError,
            hasData: vercelUsageData != null,
            loadingMessage: "Fetching Token Pass credit from AI Gateway",
            windows: usageWindows(vercelUsageData, ["session", "monthly"]),
            extras: [],
        },
    ]

    // The popup and the tooltip both label usage windows from here
    readonly property var windowLabels: ({
        session: "Session allowance (5h)",
        weekly: "Weekly allowance",
        monthly: "Monthly allowance",
        tools: "Monthly tool allowance",
    })

    readonly property var enabledServices: services.filter(service => service.enabled)

    // ============================================================
    // Timer for periodic refresh
    // ============================================================

    Timer {
        id: refreshTimer
        interval: cfg_refreshInterval * 1000
        running: hasAnyConfig
        repeat: true
        onTriggered: refreshAll()
    }

    // Ticks every minute to keep "Updated: Xm ago" text fresh
    property int timeTick: 0

    Timer {
        interval: 60000
        running: lastUpdated != null
        repeat: true
        onTriggered: timeTick++
    }

    // ============================================================
    // HTTP requests via curl (QML XMLHttpRequest strips Cookie headers)
    // ============================================================

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var handler = requestHandlers[sourceName]
            if (handler) {
                delete requestHandlers[sourceName]

                var exitCode = data["exit code"]
                var stdout = (data["stdout"] || "").trim()

                if (exitCode !== 0) {
                    handler({ error: exitCode === 28 ? "Request timed out" : "Network error" })
                } else {
                    var lastNewline = stdout.lastIndexOf('\n')
                    var statusCode = parseInt(lastNewline >= 0 ? stdout.substring(lastNewline + 1) : stdout)
                    var body = lastNewline >= 0 ? stdout.substring(0, lastNewline) : ""

                    handler({ status: statusCode, body: body })
                }
            }
            disconnectSource(sourceName)
        }
    }

    property var requestHandlers: ({})

    // Expanded by the shell at run time: the executable data engine runs commands via
    // KProcess::setShellCommand, so $HOME resolves and the source name stays constant.
    readonly property string cacheDirExpr: "\"$HOME/.cache/plasma-claude-usage\""

    function shellEscape(str) {
        return "'" + str.replace(/'/g, "'\\''") + "'"
    }

    function cookieJarExpr(name) {
        return "\"$HOME/.cache/plasma-claude-usage/cookies-" + name + ".txt\""
    }

    // Cloudflare serves an HTML interstitial under a 403/503 to clients it has not vetted.
    // That is not an authentication failure and must not be reported as an expired session.
    function isCloudflareChallenge(response) {
        return (response.status === 403 || response.status === 503)
            && /just a moment|challenge-platform|cf-browser-verification|cf_chl/i.test(response.body || "")
    }

    function scheduleRetry(delayMs, callback) {
        var timer = Qt.createQmlObject('import QtQuick; Timer { repeat: false }', root)
        timer.interval = delayMs
        timer.triggered.connect(function() {
            timer.destroy()
            callback()
        })
        timer.start()
    }

    function curlRequest(url, handler, opts) {
        opts = opts || {}

        var maxAttempts = opts.maxAttempts || 3
        var retryDelayMs = opts.retryDelayMs || 2000

        var cmd = "curl -s --max-time 15 --compressed"

        if (opts.bearerToken) {
            cmd += " -H 'Authorization: Bearer " + opts.bearerToken + "'"
        }

        // Cloudflare hands out a __cf_bm bot-management cookie on every response. Unless it
        // is stored and replayed, each request looks like a brand-new unvetted client and
        // roughly one in six comes back as a 403 challenge page instead of data.
        if (opts.cookieJar) {
            cmd += " -b " + cookieJarExpr(opts.cookieJar) + " -c " + cookieJarExpr(opts.cookieJar)
        }

        cmd += " -H 'Accept: application/json'"
        cmd += " -H 'Accept-Language: en-US,en;q=0.9'"
        cmd += " -H 'User-Agent: Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'"
        cmd += " -H 'Sec-Fetch-Site: same-origin'"
        cmd += " -H 'Sec-Fetch-Mode: cors'"
        cmd += " -H 'Sec-Fetch-Dest: empty'"

        if (opts.headers) {
            for (var i = 0; i < opts.headers.length; i++) {
                cmd += " -H " + shellEscape(opts.headers[i])
            }
        }

        cmd += " -w '\\n%{http_code}'"
        cmd += " " + shellEscape(url)

        if (opts.cookieJar) {
            cmd = "mkdir -p " + cacheDirExpr + " && " + cmd
        }

        function attempt(n) {
            requestHandlers[cmd] = function(response) {
                response.challenge = isCloudflareChallenge(response)

                // A challenge is transient: the response that carries it also sets the
                // __cf_bm cookie, so the retry usually goes through.
                var isRetryable = response.error || response.status >= 500 || response.challenge

                if (isRetryable && n < maxAttempts) {
                    scheduleRetry(retryDelayMs, function() { attempt(n + 1) })
                    return
                }

                handler(response)
            }
            executable.connectSource(cmd)
        }

        attempt(1)
    }

    // ============================================================
    // Claude data fetching (Claude Code CLI)
    // ============================================================

    function probeClaude() {
        var cmd = "command -v claude >/dev/null 2>&1; echo $?"

        requestHandlers[cmd] = function(response) {
            claudeAvailable = response.status === 0

            if (!claudeAvailable) {
                usageData = null

                if (cfg_claudeEnabled) {
                    lastError = "Claude Code CLI (claude) not found in PATH"
                }

                return
            }

            fetchClaudeUsage()
        }

        executable.connectSource(cmd)
    }

    function fetchClaudeUsage() {
        if (!hasClaudeConfig) return

        claudeLoading = true
        lastError = ""

        // /usage runs entirely locally in print mode, and polling it does not add to the request
        // history the report is built from, so this costs no API usage.
        var cmd = "timeout 45 claude -p '/usage' --output-format json 2>/dev/null; echo $?"

        requestHandlers[cmd] = function(response) {
            claudeLoading = false

            if (response.status === 124) {
                lastError = "Claude Code CLI timed out"
                return
            }

            if (response.status !== 0) {
                lastError = "Claude Code CLI failed (exit " + response.status + ")"
                return
            }

            try {
                processClaudeUsage(JSON.parse(response.body))
                lastUpdated = new Date()
            } catch (e) {
                lastError = "Failed to parse Claude Code output"
            }
        }

        executable.connectSource(cmd)
    }

    function processClaudeUsage(payload) {
        var result = payload ? payload.result : null

        if (!result) {
            lastError = "Unexpected Claude Code output"
            return
        }

        var newData = {}
        var lines = result.split("\n")

        for (var i = 0; i < lines.length; i++) {
            var entry = parseClaudeUsageLine(lines[i])

            if (!entry) continue

            if (lines[i].indexOf("Current session:") === 0) newData.session = entry
            if (lines[i].indexOf("Current week (all models):") === 0) newData.weekly = entry
        }

        if (!newData.session && !newData.weekly) {
            lastError = "No usage reported by Claude Code"
            return
        }

        usageData = newData
        lastError = ""
    }

    // e.g. "Current week (all models): 99% used · resets Nov 24, 5:59am (America/Argentina/Buenos_Aires)",
    // or "resets Nov 27, 3am" when the reset lands on the hour
    function parseClaudeUsageLine(line) {
        var percent = /(\d+)% used/.exec(line)

        if (!percent) return null

        var match = /resets (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{1,2}), (\d{1,2})(?::(\d{2}))?(am|pm)/.exec(line)
        var resetsAt = match ? claudeResetDate(match) : null

        return {
            used: parseInt(percent[1]),
            resets_at: resetsAt,
            resets_in: resetsAt ? formatTimeRemaining(resetsAt) : claudeResetText(line),
        }
    }

    // Shows the clause verbatim when the date cannot be parsed, rather than showing nothing
    function claudeResetText(line) {
        var clause = /resets ([^()·]+)/.exec(line)

        return clause ? "Resets " + clause[1].trim() : ""
    }

    // The CLI omits the year, so a reset date that lands more than a day in the past belongs to
    // the next year.
    function claudeResetDate(match) {
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var now = new Date()
        var hour = parseInt(match[3]) % 12

        if (match[5] === "pm") hour += 12

        var resetsAt = new Date(now.getFullYear(), months.indexOf(match[1]), parseInt(match[2]), hour, match[4] ? parseInt(match[4]) : 0)

        if (resetsAt - now < -86400000) resetsAt.setFullYear(now.getFullYear() + 1)

        return resetsAt
    }

    // ============================================================
    // GLM data fetching
    // ============================================================

    function fetchGlmUsage() {
        if (!cfg_glmEnabled || !cfg_glmToken) return

        glmLoading = true
        glmError = ""

        curlRequest("https://api.z.ai/api/monitor/usage/quota/limit", function(response) {
            glmLoading = false

            if (response.error) {
                glmError = response.error
                return
            }

            if (response.challenge) {
                glmError = "Cloudflare challenge - will retry"
                return
            }

            if (response.status === 401 || response.status === 403) {
                glmError = "GLM token expired - update in config"
                return
            }

            if (response.status !== 200) {
                glmError = "Failed to fetch GLM limits: " + response.status
                return
            }

            try {
                var data = JSON.parse(response.body)
                processGlmData(data)
                lastUpdated = new Date()
            } catch (e) {
                glmError = "Failed to parse GLM data"
            }
        }, {
            bearerToken: cfg_glmToken,
            cookieJar: "glm",
        })
    }

    function processGlmData(response) {
        if (!response.data || !response.data.limits) {
            glmError = "No limits data found"
            return
        }

        var newData = {}

        for (var i = 0; i < response.data.limits.length; i++) {
            var limit = response.data.limits[i]
            var resetsAt = new Date(limit.nextResetTime)
            var entry = {
                used: limit.percentage,
                resets_at: resetsAt,
                resets_in: formatTimeRemaining(resetsAt),
            }

            if (limit.type === "TOKENS_LIMIT") newData.session = entry
            if (limit.type === "TIME_LIMIT") newData.tools = entry
        }

        glmUsageData = newData
        glmError = ""
    }

    // ============================================================
    // Codex (OpenAI) data fetching
    // ============================================================

    function probeCodex() {
        var cmd = "command -v codex >/dev/null 2>&1; echo $?"

        requestHandlers[cmd] = function(response) {
            codexAvailable = response.status === 0

            if (!codexAvailable) {
                codexUsageData = null

                if (cfg_codexEnabled) {
                    codexError = "Codex CLI (codex) not found in PATH"
                }

                return
            }

            fetchCodexUsage()
        }

        executable.connectSource(cmd)
    }

    // The Codex CLI has no usage command, but its app server answers account/rateLimits/read with
    // the same windows ChatGPT shows, and it refreshes the login itself
    readonly property string codexRateLimitsScript: Qt.resolvedUrl("../code/codex-rate-limits.sh").toString().replace(/^file:\/\//, "")

    function fetchCodexUsage() {
        if (!hasCodexConfig) return

        codexLoading = true
        codexError = ""

        var cmd = "bash " + shellEscape(codexRateLimitsScript) + "; echo $?"

        requestHandlers[cmd] = function(response) {
            codexLoading = false

            if (response.status !== 0) {
                codexError = "Codex CLI returned no usage - run 'codex' to check the login"
                return
            }

            try {
                var message = JSON.parse(response.body)

                if (message.error) {
                    codexError = "Codex CLI: " + message.error.message
                    return
                }

                processCodexData(message.result.rateLimits)
                lastUpdated = new Date()
            } catch (e) {
                codexError = "Failed to parse Codex data"
            }
        }

        executable.connectSource(cmd)
    }

    // Plans differ in their windows: Plus has 5-hour and weekly ones, Free a single 30-day one,
    // so each window is filed by its duration rather than by being primary or secondary
    function codexWindowKey(window, fallback) {
        var minutes = window.windowDurationMins

        if (minutes == null) return fallback
        if (minutes <= 24 * 60) return "session"
        if (minutes <= 7 * 24 * 60) return "weekly"

        return "monthly"
    }

    function processCodexData(rateLimits) {
        var newData = {}
        var windows = [[rateLimits.primary, "session"], [rateLimits.secondary, "weekly"]]

        windows.forEach(entry => {
            var window = entry[0]

            if (window == null) return

            var resetsAt = window.resetsAt == null ? null : new Date(window.resetsAt * 1000)

            newData[codexWindowKey(window, entry[1])] = {
                used: window.usedPercent,
                resets_at: resetsAt,
                resets_in: formatTimeRemaining(resetsAt),
            }
        })

        if (rateLimits.credits) {
            newData.credits = {
                hasCredits: rateLimits.credits.hasCredits,
                unlimited: rateLimits.credits.unlimited,
                balance: rateLimits.credits.balance == null ? null : parseFloat(rateLimits.credits.balance),
            }
        }

        codexUsageData = newData
        codexError = ""
    }

    // ============================================================
    // Antigravity (agy CLI) data fetching
    // ============================================================

    function probeAntigravity() {
        var cmd = "command -v agy >/dev/null 2>&1; echo $?"

        requestHandlers[cmd] = function(response) {
            antigravityAvailable = response.status === 0

            if (!antigravityAvailable) {
                antigravityUsageData = null

                if (cfg_antigravityEnabled) {
                    antigravityError = "Antigravity CLI (agy) not found in PATH"
                }

                return
            }

            fetchAntigravityUsage()
        }

        executable.connectSource(cmd)
    }

    function fetchAntigravityUsage() {
        if (!hasAntigravityConfig) return

        antigravityLoading = true
        antigravityError = ""

        // agy keeps its OAuth token in KWallet and refreshes it itself, so the applet shells out
        // to its quota command instead of calling the API. --log-file keeps every poll out of
        // ~/.gemini/antigravity-cli/log.
        var cmd = "mkdir -p " + cacheDirExpr
            + " && timeout 30 agy -p '/quota' --output-format json --log-file \"$HOME/.cache/plasma-claude-usage/antigravity-cli.log\""
            + " 2>/dev/null; echo $?"

        requestHandlers[cmd] = function(response) {
            antigravityLoading = false

            if (response.status === 124) {
                antigravityError = "Antigravity CLI timed out"
                return
            }

            if (response.status !== 0) {
                antigravityError = "Antigravity CLI failed (exit " + response.status + ")"
                return
            }

            try {
                processAntigravityData(JSON.parse(response.body))
                lastUpdated = new Date()
            } catch (e) {
                antigravityError = "Failed to parse Antigravity data"
            }
        }

        executable.connectSource(cmd)
    }

    function processAntigravityData(payload) {
        var groups = payload && payload.command && payload.command.data ? payload.command.data.groups : null

        if (!groups) {
            antigravityError = "Unexpected Antigravity output"
            return
        }

        var newData = {}

        for (var i = 0; i < groups.length; i++) {
            if (groups[i].name !== "Gemini Models") continue

            var buckets = groups[i].buckets || []

            for (var j = 0; j < buckets.length; j++) {
                var bucket = buckets[j]

                if (bucket.remaining_fraction == null) continue

                var entry = {
                    used: (1 - bucket.remaining_fraction) * 100,
                    resets_at: bucket.reset_time ? new Date(bucket.reset_time) : null,
                    resets_in: bucket.reset_time ? formatTimeRemaining(new Date(bucket.reset_time)) : "",
                }

                if (bucket.window === "5h") newData.session = entry
                if (bucket.window === "weekly") newData.weekly = entry
            }
        }

        if (!newData.session && !newData.weekly) {
            antigravityError = "No Gemini quota reported by Antigravity"
            return
        }

        antigravityUsageData = newData
        antigravityError = ""
    }

    // ============================================================
    // Vercel Token Pass (AI Gateway) data fetching
    // ============================================================

    function fetchVercelUsage() {
        if (!hasVercelConfig) return

        vercelLoading = true
        vercelError = ""

        curlRequest("https://ai-gateway.vercel.sh/v1/credits", function(response) {
            vercelLoading = false

            if (response.error) {
                vercelError = response.error
                return
            }

            if (response.status === 401 || response.status === 403) {
                vercelError = "AI Gateway API key rejected - update in config"
                return
            }

            if (response.status !== 200) {
                vercelError = "Failed to fetch Token Pass credit: " + response.status
                return
            }

            var data

            try {
                data = JSON.parse(response.body)
            } catch (e) {
                vercelError = "Failed to parse Token Pass data"
                return
            }

            vercelLoading = true

            fetchVercelSpend(data.token_pass, function(spend) {
                vercelLoading = false
                processVercelData(data, spend)
                lastUpdated = new Date()
            })
        }, {
            bearerToken: cfg_vercelToken,
        })
    }

    // Calls back with the dollars the pass has covered this billing cycle, or null when the
    // Vercel CLI cannot report them
    function fetchVercelSpend(pass, callback) {
        if (pass == null || pass.resets_at == null) {
            callback(null)
            return
        }

        var cmd = "timeout 30 vercel metrics vercel.ai_gateway.request.cost --all --aggregation sum"
            + " -q 'aiProvider:token-pass' --json"
            + " --since " + shellEscape(vercelCycleStart(new Date(pass.resets_at)).toISOString())
            // The CLI ends its JSON without a newline, so a plain echo would join the exit code to it
            + " 2>/dev/null; printf '\\n%s' $?"

        requestHandlers[cmd] = function(response) {
            var spend = null

            if (response.status === 0) {
                try {
                    var summary = JSON.parse(response.body).summary

                    spend = summary.length === 0 ? 0 : summary[0].vercel_ai_gateway_request_cost_sum
                } catch (e) {
                    console.warn("Failed to parse Vercel CLI metrics:", e)
                }
            }

            callback(typeof spend === "number" ? spend : null)
        }

        executable.connectSource(cmd)
    }

    // The pass renews monthly. Day 0 of the reset month is the last day of the previous one,
    // which keeps a reset on the 31st from overflowing back into the reset month.
    function vercelCycleStart(resetsAt) {
        var start = new Date(resetsAt)
        var lastDay = new Date(Date.UTC(resetsAt.getUTCFullYear(), resetsAt.getUTCMonth(), 0)).getUTCDate()

        start.setUTCDate(1)
        start.setUTCMonth(start.getUTCMonth() - 1)
        start.setUTCDate(Math.min(resetsAt.getUTCDate(), lastDay))

        return start
    }

    // /v1/credits reports dollars, not percentages. The session percentage comes from the 5-hour
    // window, which Token Pass Plus does not have.
    function processVercelData(data, spend) {
        var pass = data.token_pass

        if (pass == null) {
            vercelUsageData = null
            vercelError = "No active Token Pass on this team"
            return
        }

        var passWindow = pass.window
        var windowLimit = passWindow == null ? 0 : parseFloat(passWindow.limit)

        if (windowLimit <= 0) {
            vercelUsageData = null
            vercelError = "Token Pass Plus reports no 5-hour window to measure usage against"
            return
        }

        var windowResetsAt = passWindow.resets_at == null ? null : new Date(passWindow.resets_at)
        var resetsAt = pass.resets_at == null ? null : new Date(pass.resets_at)
        var newData = {
            session: {
                used: parseFloat(passWindow.used) / windowLimit * 100,
                resets_at: windowResetsAt,
                resets_in: windowResetsAt == null ? "Starts on your next request" : formatTimeRemaining(windowResetsAt),
            },
        }

        // remaining can equal granted on a pass that has been used, so it cannot give the usage
        // alone. This is the calculation behind the percentage in the Vercel dashboard.
        if (pass.granted != null && pass.remaining != null && spend != null) {
            var remaining = parseFloat(pass.remaining)
            var used = Math.max(parseFloat(pass.granted) - remaining, spend)
            var total = used + remaining

            newData.monthly = {
                used: total > 0 ? used / total * 100 : 0,
                resets_at: resetsAt,
                resets_in: formatTimeRemaining(resetsAt),
            }
        }

        vercelUsageData = newData
        vercelError = ""
    }

    // ============================================================
    // Shared utilities
    // ============================================================

    function refreshAll() {
        if (isLoading) return

        if (hasClaudeConfig) fetchClaudeUsage()
        if (hasGlmConfig) fetchGlmUsage()
        if (hasCodexConfig) fetchCodexUsage()
        if (hasAntigravityConfig) fetchAntigravityUsage()
        if (hasVercelConfig) fetchVercelUsage()
    }

    function formatTimeRemaining(resetsAt) {
        if (!resetsAt) return ""

        var now = new Date()
        var diff = resetsAt - now

        if (diff <= 0) return "Resets soon"

        var totalSeconds = Math.floor(diff / 1000)
        var hours = Math.floor(totalSeconds / 3600)
        var minutes = Math.floor((totalSeconds % 3600) / 60)
        var days = Math.floor(hours / 24)

        if (days > 0) {
            return "Resets on " + resetsAt.toLocaleString(Qt.locale(), "ddd MMM d") + " at " + resetsAt.toLocaleTimeString(Qt.locale(), "HH:mm")
        }

        if (hours > 0) return "Resets in " + hours + "h " + minutes + "m"

        return "Resets in " + minutes + "m"
    }

    function getUsageColor(percentage) {
        if (percentage >= cfg_criticalThreshold) {
            return Kirigami.Theme.negativeTextColor
        } else if (percentage >= cfg_warningThreshold) {
            return Kirigami.Theme.neutralTextColor
        }
        return Kirigami.Theme.highlightColor
    }

    function formatTimeSince(date, _tick) {
        if (!date) return "Never"

        var now = new Date()
        var diff = Math.floor((now - date) / 1000)

        if (diff < 60) return "Just now"
        if (diff < 3600) return Math.floor(diff / 60) + "m ago"
        if (diff < 86400) return Math.floor(diff / 3600) + "h ago"

        return Math.floor(diff / 86400) + "d ago"
    }

    function usageWindows(data, keys) {
        if (data == null) return []

        return keys
            .filter(key => data[key] != null)
            .map(key => ({
                label: windowLabels[key],
                used: data[key].used,
                resets_in: data[key].resets_in,
                color: getUsageColor(data[key].used),
            }))
    }

    function codexCreditsExtras(data) {
        if (data == null || data.credits == null || !data.credits.hasCredits || data.credits.unlimited) return []

        return [{
            label: "Credits Balance",
            value: data.credits.balance == null ? "—" : "$" + data.credits.balance.toFixed(2),
        }]
    }

    // ============================================================
    // Tooltip
    // ============================================================

    toolTipMainText: "Subscription Usage"
    toolTipSubText: {
        var parts = []

        enabledServices.forEach(service => service.windows.forEach(usage => {
            var text = service.name + " " + usage.label + ": " + Math.round(usage.used) + "%"
            if (usage.resets_in) text += " - " + usage.resets_in
            parts.push(text)
        }))

        if (parts.length > 0) return parts.join("\n")
        if (!hasAnyConfig) return "No service configured"

        var failed = enabledServices.find(service => service.error !== "")

        return failed ? failed.error : "Loading..."
    }

    // Watch for configuration changes
    onCfg_claudeEnabledChanged: {
        if (cfg_claudeEnabled) probeClaude()
        else usageData = null
    }

    onCfg_glmEnabledChanged: {
        if (cfg_glmEnabled) fetchGlmUsage()
        else glmUsageData = null
    }

    onCfg_codexEnabledChanged: {
        if (cfg_codexEnabled) probeCodex()
        else codexUsageData = null
    }

    onCfg_antigravityEnabledChanged: {
        if (cfg_antigravityEnabled) probeAntigravity()
        else antigravityUsageData = null
    }

    onCfg_vercelEnabledChanged: {
        if (cfg_vercelEnabled) fetchVercelUsage()
        else vercelUsageData = null
    }

    onCfg_vercelTokenChanged: {
        vercelUsageData = null
        if (cfg_vercelToken) fetchVercelUsage()
    }

    onCfg_glmTokenChanged: {
        glmUsageData = null
        if (cfg_glmToken) {
            fetchGlmUsage()
        }
    }

    // ============================================================
    // Compact Representation (System Tray)
    // ============================================================

    compactRepresentation: PlasmaComponents.AbstractButton {
        id: compactRep

        readonly property int ringCount: Math.max(enabledServices.length, 1)
        readonly property real ringSize: Math.min(height, width / ringCount) - Kirigami.Units.smallSpacing

        // A ring hides while its first fetch runs, then stays up through later refreshes
        readonly property var rings: enabledServices.filter(service => !service.loading || service.hasData)

        Layout.minimumWidth: Kirigami.Units.gridUnit * 1.6 * ringCount
        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.6 * ringCount
        Layout.maximumWidth: Kirigami.Units.gridUnit * 1.6 * ringCount
        Layout.minimumHeight: Kirigami.Units.gridUnit * 2
        Layout.preferredHeight: Kirigami.Units.gridUnit * 2

        onClicked: root.expanded = !root.expanded

        PlasmaComponents.BusyIndicator {
            anchors.centerIn: parent
            running: compactRep.rings.length === 0 && isLoading
            visible: running
            implicitWidth: Kirigami.Units.gridUnit
            implicitHeight: Kirigami.Units.gridUnit
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: compactRep.rings

                delegate: UsageRing {
                    required property var modelData

                    Layout.preferredWidth: compactRep.ringSize
                    Layout.preferredHeight: compactRep.ringSize
                    letter: modelData.letter
                    hasError: modelData.error !== "" && !modelData.hasData
                    hasData: modelData.windows.length > 0
                    used: hasData ? modelData.windows[0].used : 0
                    progressColor: hasData ? modelData.windows[0].color : Kirigami.Theme.highlightColor
                }
            }
        }
    }

    // ============================================================
    // Full Representation (Popup)
    // ============================================================

    fullRepresentation: ColumnLayout {
        id: fullRep

        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        spacing: 0

        // Header
        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: "Subscription Usage"
                font.bold: true
                font.pixelSize: Kirigami.Units.gridUnit * 1.1
                Layout.fillWidth: true
            }

            PlasmaComponents.ToolButton {
                icon.name: "view-refresh"
                display: PlasmaComponents.AbstractButton.IconOnly
                onClicked: refreshAll()
                enabled: !isLoading && hasAnyConfig
                PlasmaComponents.ToolTip.text: "Refresh"
                PlasmaComponents.ToolTip.visible: hovered
            }

            PlasmaComponents.ToolButton {
                icon.name: "configure"
                display: PlasmaComponents.AbstractButton.IconOnly
                onClicked: plasmoid.internalAction("configure").trigger()
                PlasmaComponents.ToolTip.text: "Configure"
                PlasmaComponents.ToolTip.visible: hovered
            }
        }

        // Neither configured message
        ColumnLayout {
            visible: !hasAnyConfig
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing

            Item { Layout.fillHeight: true }

            Kirigami.Icon {
                source: "dialog-information"
                implicitWidth: Kirigami.Units.gridUnit * 3
                implicitHeight: Kirigami.Units.gridUnit * 3
                Layout.alignment: Qt.AlignHCenter
            }

            PlasmaComponents.Label {
                text: "Configure at least one service"
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            PlasmaComponents.Label {
                text: "Click the configure button to pick\nthe services you want to track"
                font.pixelSize: Kirigami.Units.gridUnit * 0.8
                color: Kirigami.Theme.disabledTextColor
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.rightMargin: Kirigami.Units.gridUnit
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            Item { Layout.fillHeight: true }
        }

        Repeater {
            model: enabledServices

            delegate: ServiceSection {
                required property var modelData
                required property int index

                service: modelData
                showSeparator: index > 0
            }
        }

        // Footer with last updated time
        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            Layout.topMargin: Kirigami.Units.largeSpacing
            text: hasAnyConfig ? "Updated: " + formatTimeSince(lastUpdated, timeTick) : ""
            font.pixelSize: Kirigami.Units.gridUnit * 0.7
            color: Kirigami.Theme.disabledTextColor
            horizontalAlignment: Text.AlignRight
        }
    }

    // ============================================================
    // Initialization
    // ============================================================

    Component.onCompleted: {
        probeClaude()
        if (hasGlmConfig) fetchGlmUsage()
        probeCodex()
        probeAntigravity()
        if (hasVercelConfig) fetchVercelUsage()
    }
}
