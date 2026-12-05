pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Weather from Open-Meteo (free, no API key).
// NOT polling: refresh() is only called when the peek/dashboard opens,
// and only fetches if the data is older than 30 minutes.
Singleton {
    id: root

    // Location: set it in the Settings window (Desktop page).
    readonly property real lat: Prefs.weatherLat
    readonly property real lon: Prefs.weatherLon
    readonly property string place: Prefs.weatherPlace
    property string locationStatus: ""

    // Look up a city name once (Open-Meteo geocoding).
    function setLocation(name) {
        if (name.trim() === "" || geo.running) return;
        locationStatus = "Searching…";
        geo.command = ["curl", "-sf", "--max-time", "10",
            "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name.trim())];
        geo.running = true;
    }

    Process {
        id: geo
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text).results[0];
                    Prefs.weatherLat = r.latitude;
                    Prefs.weatherLon = r.longitude;
                    Prefs.weatherPlace = r.name;
                    root.locationStatus = "Set to " + r.name + ", " + (r.country ?? "");
                    root.ready = false;
                    root.refresh();
                } catch (e) {
                    root.locationStatus = "City not found or no connection";
                }
            }
        }
    }

    property bool ready: false
    property bool error: false
    property real temp: 0
    property real feels: 0
    property int code: 0
    property bool isDay: true
    property real hi: 0
    property real lo: 0
    property var hourly: []     // [{ time, temp, code, rain }]
    property real fetchedAt: 0

    readonly property string url: "https://api.open-meteo.com/v1/forecast"
        + "?latitude=" + lat + "&longitude=" + lon
        + "&current=temperature_2m,apparent_temperature,weather_code,is_day"
        + "&hourly=temperature_2m,weather_code,precipitation_probability"
        + "&daily=temperature_2m_max,temperature_2m_min"
        + "&timezone=auto&forecast_days=2"

    function refresh() {
        if (fetch.running) return;
        if (ready && Date.now() - fetchedAt < 30 * 60 * 1000) return;
        fetch.running = true;
    }

    function parse(text) {
        try {
            const j = JSON.parse(text);
            const c = j.current;
            temp = c.temperature_2m;
            feels = c.apparent_temperature;
            code = c.weather_code;
            isDay = c.is_day === 1;
            hi = j.daily.temperature_2m_max[0];
            lo = j.daily.temperature_2m_min[0];

            const times = j.hourly.time;
            const idx = Math.max(0, times.indexOf(c.time.slice(0, 13) + ":00"));
            const h = [];
            for (let k = 1; k <= 4; k++) {
                const i = idx + k * 3;
                if (i >= times.length) break;
                h.push({
                    time: times[i].slice(11, 16),
                    temp: Math.round(j.hourly.temperature_2m[i]),
                    code: j.hourly.weather_code[i],
                    rain: j.hourly.precipitation_probability[i]
                });
            }
            hourly = h;
            fetchedAt = Date.now();
            ready = true;
            error = false;
        } catch (e) {
            error = true;
        }
    }

    // Nerd Font weather icons (nf-weather) by WMO code.
    function icon(c, day) {
        if (day === undefined) day = true;
        if (c === 0) return day ? "\ue30d" : "\ue32b";
        if (c <= 2) return day ? "\ue302" : "\ue312";
        if (c === 3) return "\ue312";
        if (c <= 48) return "\ue313";
        if (c <= 57) return "\ue319";
        if (c <= 67) return "\ue318";
        if (c <= 77) return "\ue31a";
        if (c <= 82) return "\ue319";
        if (c <= 86) return "\ue31a";
        return "\ue31d";
    }

    function describe(c) {
        if (c === 0) return "Clear";
        if (c === 1) return "Mostly clear";
        if (c === 2) return "Partly cloudy";
        if (c === 3) return "Overcast";
        if (c <= 48) return "Fog";
        if (c <= 57) return "Drizzle";
        if (c <= 67) return "Rain";
        if (c <= 77) return "Snow";
        if (c <= 82) return "Showers";
        if (c <= 86) return "Snow showers";
        return "Thunderstorm";
    }

    Process {
        id: fetch
        command: ["curl", "-sf", "--max-time", "10", root.url]
        stdout: StdioCollector {
            onStreamFinished: if (this.text !== "") root.parse(this.text)
        }
        onExited: code => { if (code !== 0) root.error = true; }
    }
}
