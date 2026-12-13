using Toybox.Graphics;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.WatchUi;
using Toybox.Weather;

// GS 55 watch face view - implements the final v6 design (see DESIGN.md).
// 208x208 screen. Rectangular G-Shock frame, wider than tall, all-white
// segment text, PM/seconds column at the right of the time.
// Only the 8 Forerunner 55 display colours are used (black/white/yellow here).
class GshockView extends WatchUi.WatchFace {

    // layout constants from the design spec (v6.py)
    var TIME_X = 30;
    var TIME_Y = 80;
    var ROW_Y = 57;        // top row (day / date) text top
    var LEFT_X = 36;       // left column x (day, battery)
    var RIGHT_X = 172;     // right edge for date box / seconds column / temp

    var _timeFont;
    var _secFont;
    var _pmFont;
    var _smallFont;

    var _timeAdv;          // advance of one time digit (fixed-slot offset)
    var _secY;             // y of the seconds text (bottom-aligned with time)
    var _secColX;          // x of the PM/seconds column
    var _secClip;          // [x, y, w, h] clip rect for partial updates
    var _botY;             // y of the bottom row (battery / temperature)

    var _lowPower = false;
    var _partialAllowed = true;

    var DAY_NAMES = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];

    function initialize() {
        WatchFace.initialize();
    }

    function setPartialUpdatesAllowed(allowed) {
        _partialAllowed = allowed;
    }

    // Chamfered-rectangle point list, same order as rect_pts() in v6.py.
    function octPoints(x0, y0, x1, y1, c) {
        return [
            [x0 + c, y0], [x1 - c, y0],
            [x1, y0 + c], [x1, y1 - c],
            [x1 - c, y1], [x0 + c, y1],
            [x0, y1 - c], [x0, y0 + c]
        ];
    }

    function onLayout(dc) {
        _timeFont = WatchUi.loadResource(Rez.Fonts.timeFont);
        _secFont = WatchUi.loadResource(Rez.Fonts.secFont);
        _pmFont = WatchUi.loadResource(Rez.Fonts.pmFont);
        _smallFont = WatchUi.loadResource(Rez.Fonts.smallFont);

        var timeH = dc.getFontHeight(_timeFont);
        var secH = dc.getFontHeight(_secFont);

        // seconds bottom-aligned with the time; bottom row 6 px below the time
        _secY = TIME_Y + timeH - secH;
        _botY = TIME_Y + timeH + 8;

        _timeAdv = dc.getTextWidthInPixels("0", _timeFont);

        // DSEG digits are fixed-advance, so "00" gives the column width.
        var secW = dc.getTextWidthInPixels("00", _secFont);
        _secColX = RIGHT_X - secW;
        _secClip = [_secColX - 2, _secY - 2, secW + 4, secH + 4];
    }

    function onShow() {
    }

    function onHide() {
    }

    function onEnterSleep() {
        _lowPower = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() {
        _lowPower = false;
        WatchUi.requestUpdate();
    }

    function drawFrame(dc) {
        // outer yellow ring
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(octPoints(20, 42, 188, 166, 13));
        // black band
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(octPoints(23, 45, 185, 163, 11));
        // LCD panel
        dc.fillPolygon(octPoints(30, 52, 178, 156, 8));
        // thin white inner outline
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var inner = octPoints(30, 52, 178, 156, 8);
        for (var i = 0; i < inner.size(); i++) {
            var p1 = inner[i];
            var p2 = inner[(i + 1) % inner.size()];
            dc.drawLine(p1[0], p1[1], p2[0], p2[1]);
        }
        // tiny yellow shield mark, top centre of the band (no text)
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[100, 44], [108, 44], [104, 50]]);
        // four screw dots in the band corners
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(31, 53, 2);
        dc.fillCircle(177, 53, 2);
        dc.fillCircle(31, 155, 2);
        dc.fillCircle(177, 155, 2);
    }

    function temperatureString() {
        var conditions = Weather.getCurrentConditions();
        if (conditions == null || conditions.temperature == null) {
            return "--°";
        }
        var t = conditions.temperature;   // degrees Celsius
        var unit = "C";
        if (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE) {
            t = (t * 9.0 / 5.0 + 32.0).toNumber();
            unit = "F";
        }
        return t.toString() + "°" + unit;
    }

    function onUpdate(dc) {
        if (_timeFont == null) {
            onLayout(dc);
        }

        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        drawFrame(dc);

        // bezel labels in the watch's built-in system font (Roboto
        // Condensed) - no bitmap font files to corrupt (Mohammed,
        // 2026-12-11). Sizes are the device's fixed steps.
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.drawText(104, 15, Graphics.FONT_XTINY, "FR-55",
            Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(104, 170, Graphics.FONT_XTINY,
            "GPS", Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // --- top row: day (left), boxed date (right) ---
        dc.drawText(LEFT_X, ROW_Y, _smallFont, DAY_NAMES[info.day_of_week - 1],
            Graphics.TEXT_JUSTIFY_LEFT);

        var monStr = info.month.format("%02d");
        var dayStr = info.day.format("%02d");
        // hyphen from the small font, midway between month and day
        // (Mohammed, 2026-12-11; replaces the drawn dot)
        var dateStr = monStr + "-" + dayStr;
        var dateW = dc.getTextWidthInPixels(dateStr, _smallFont);
        var dx = 168 - dateW;
        dc.drawRectangle(dx - 4, 54, 176 - dx, 20);
        dc.drawText(dx, ROW_Y, _smallFont, dateStr, Graphics.TEXT_JUSTIFY_LEFT);

        // --- middle row: time, PM/seconds column at its right ---
        var hour = info.hour % 12;
        if (hour == 0) {
            hour = 12;
        }
        var ampm = (info.hour < 12) ? "AM" : "PM";
        var timeStr = hour.format("%d") + ":" + info.min.format("%02d");
        // Fixed slots, like the real G-Shock: a single-digit hour leaves
        // its tens slot blank, so minutes and the seconds column never
        // shift. Without this, a two-digit hour ("11:31") ran into the
        // seconds column and the partial-update clip erased its last
        // digit (Mohammed's catch, 2026-12-12).
        var timeX = TIME_X + ((hour < 10) ? _timeAdv : 0);
        dc.drawText(timeX, TIME_Y, _timeFont, timeStr, Graphics.TEXT_JUSTIFY_LEFT);

        var secStr = info.sec.format("%02d");
        var pmW = dc.getTextWidthInPixels(ampm, _pmFont);
        var secW = dc.getTextWidthInPixels(secStr, _secFont);
        var pmX = _secColX + ((secW - pmW) / 2).toNumber();
        dc.drawText(pmX, TIME_Y, _pmFont, ampm, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(_secColX, _secY, _secFont, secStr, Graphics.TEXT_JUSTIFY_LEFT);

        // --- bottom row: battery (left), temperature (right) ---
        var battStr = System.getSystemStats().battery.toNumber().toString() + "%";
        dc.drawText(LEFT_X, _botY, _smallFont, battStr, Graphics.TEXT_JUSTIFY_LEFT);

        var tempStr = temperatureString();
        var tempW = dc.getTextWidthInPixels(tempStr, _smallFont);
        dc.drawText(RIGHT_X - tempW, _botY, _smallFont, tempStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Redraw only the seconds digits, once per second, inside a small clip
    // region so the partial-update power budget is respected.
    function onPartialUpdate(dc) {
        if (!_partialAllowed || _secFont == null) {
            return;
        }
        var secStr = System.getClockTime().sec.format("%02d");

        dc.setClip(_secClip[0], _secClip[1], _secClip[2], _secClip[3]);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRectangle(_secClip[0], _secClip[1], _secClip[2], _secClip[3]);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_secColX, _secY, _secFont, secStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.clearClip();
    }
}
