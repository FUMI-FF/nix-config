"""Status popup with one-click dismissal anywhere outside its panel."""

import argparse
import signal
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell, Pango  # noqa: E402


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--style", required=True)
    parser.add_argument("--monitor")
    parser.add_argument("--location", default="top_right")
    parser.add_argument("--xoffset", type=int, default=-12)
    parser.add_argument("--yoffset", type=int, default=48)
    parser.add_argument("--global-top", type=int)
    parser.add_argument("--width", type=int, default=640)
    args = parser.parse_args()
    labels = sys.stdin.read().splitlines()

    display = Gdk.Display.get_default()
    if display is None or not GtkLayerShell.is_supported():
        raise SystemExit("Bluetooth popup requires a Wayland layer-shell session")

    monitors = [display.get_monitor(i) for i in range(display.get_n_monitors())]
    screen = Gdk.Screen.get_default()
    target = next(
        (m for i, m in enumerate(monitors) if screen.get_monitor_plug_name(i) == args.monitor),
        display.get_primary_monitor() or monitors[0],
    )
    provider = Gtk.CssProvider()
    provider.load_from_path(args.style)
    Gtk.StyleContext.add_provider_for_screen(
        Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )

    windows = []

    def dismiss(*_args):
        Gtk.main_quit()
        return True

    def key_pressed(_window, event):
        if event.keyval == Gdk.KEY_Escape:
            return dismiss()
        return False

    for monitor in monitors:
        window = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        window.set_name("bluetooth-backdrop")
        window.set_decorated(False)
        window.set_app_paintable(True)
        window.set_visual(window.get_screen().get_rgba_visual())
        GtkLayerShell.init_for_window(window)
        GtkLayerShell.set_namespace(window, "bluetooth-menu")
        GtkLayerShell.set_monitor(window, monitor)
        GtkLayerShell.set_layer(window, GtkLayerShell.Layer.OVERLAY)
        # Cover the bar as well as the desktop. Clicks are consumed here, so
        # dismissing over the Bluetooth button cannot reopen the popup.
        GtkLayerShell.set_exclusive_zone(window, -1)
        for edge in (
            GtkLayerShell.Edge.TOP,
            GtkLayerShell.Edge.BOTTOM,
            GtkLayerShell.Edge.LEFT,
            GtkLayerShell.Edge.RIGHT,
        ):
            GtkLayerShell.set_anchor(window, edge, True)
        GtkLayerShell.set_keyboard_mode(
            window,
            GtkLayerShell.KeyboardMode.EXCLUSIVE
            if monitor == target
            else GtkLayerShell.KeyboardMode.NONE,
        )
        window.connect("key-press-event", key_pressed)

        backdrop = Gtk.EventBox()
        backdrop.set_visible_window(False)
        backdrop.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        backdrop.connect("button-press-event", dismiss)
        layout = Gtk.Fixed()
        backdrop.add(layout)
        window.add(backdrop)

        if monitor == target:
            geometry = monitor.get_geometry()
            width = min(args.width, geometry.width - 24)
            left = (
                args.xoffset
                if args.location == "top_left"
                else geometry.width - width + args.xoffset
            )
            left = max(12, min(left, geometry.width - width - 12))
            top = (
                args.global_top - geometry.y
                if args.global_top is not None
                else args.yoffset
            )
            top = max(0, min(top, geometry.height - 80))
            panel = Gtk.EventBox()
            panel.set_name("bluetooth-panel")
            panel.set_size_request(width, -1)
            panel.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
            # Status rows are read-only; clicking inside does not dismiss.
            panel.connect("button-press-event", lambda *_: True)
            scroll = Gtk.ScrolledWindow()
            scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
            max_height = min(420, geometry.height - top - 24)
            rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            row_labels = []
            for text in labels:
                row = Gtk.Box()
                row.set_name("bluetooth-row")
                label = Gtk.Label(label=text, xalign=0)
                label.set_line_wrap(True)
                label.set_line_wrap_mode(Pango.WrapMode.WORD_CHAR)
                label.set_max_width_chars(1)
                label.set_size_request(max(1, width - 40), -1)
                row.pack_start(label, True, True, 0)
                rows.pack_start(row, False, False, 0)
                row_labels.append(label)
            scroll.add(rows)
            panel.add(scroll)
            layout.put(panel, left, top)
            # Gtk.Fixed cannot negotiate height-for-width through a scroller.
            # Measure wrapped text explicitly so the viewport shows whole rows.
            content_height = max(0, len(row_labels) - 1) * 2
            for label in row_labels:
                text_layout = label.create_pango_layout(label.get_text())
                text_layout.set_width(max(1, width - 40) * Pango.SCALE)
                text_layout.set_wrap(Pango.WrapMode.WORD_CHAR)
                content_height += text_layout.get_pixel_size()[1] + 20
            scroll.set_min_content_height(min(content_height, max_height))
            scroll.set_max_content_height(max_height)

        window.show_all()
        windows.append(window)

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, dismiss)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, dismiss)
    Gtk.main()
    for window in windows:
        window.destroy()


if __name__ == "__main__":
    main()
