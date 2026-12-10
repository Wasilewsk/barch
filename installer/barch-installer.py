#!/usr/bin/env python3
# barch-installer - the graphical installer of barch.
#
# It asks for each part of the system and writes a plan file. Then it runs
# barch-install with that plan and shows every line of output as text, so a
# screen reader reads the install as it goes.
#
# Every control has a label or an accessible name, and every control works
# from the keyboard alone. The choices use check buttons, which Orca and Linda
# read as "checked" or "not checked".
#
# Run it from the barch live system: it needs root and GTK 4.

import os
import subprocess
import sys
import tempfile
import threading

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import GLib, Gtk  # noqa: E402

APP_ID = "org.barch.Installer"
INSTALLER = os.environ.get("BARCH_INSTALL", "/usr/share/barch/barch-install")
PLAN_PATH = os.path.join(tempfile.gettempdir(), "barch-plan.txt")


def a11y(widget, name):
    """Give a widget a name that a screen reader speaks."""
    try:
        widget.update_property([Gtk.AccessibleProperty.LABEL], [name])
    except AttributeError:  # GTK older than 4.10
        pass
    return widget


def heading(text):
    label = Gtk.Label(label=text, xalign=0, wrap=True)
    label.add_css_class("title-2")
    return label


def body(text):
    label = Gtk.Label(label=text, xalign=0, wrap=True, max_width_chars=70)
    return label


def disks():
    """Return the disks this machine has, as /dev/... paths."""
    found = []
    for name in sorted(os.listdir("/sys/block")) if os.path.isdir("/sys/block") else []:
        if name.startswith(("loop", "ram", "sr", "zram", "dm-")):
            continue
        path = "/dev/" + name
        if os.path.exists(path):
            found.append(path)
    return found


class Installer(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID)
        self.window = None

    def do_activate(self):
        if self.window is None:
            self.window = MainWindow(self)
        self.window.present()


class MainWindow(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="Install barch")
        self.set_default_size(820, 620)

        self.plan = {}

        header = Gtk.HeaderBar()
        self.set_titlebar(header)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)

        self.stack.add_named(self.page_welcome(), "welcome")
        self.stack.add_named(self.page_system(), "system")
        self.stack.add_named(self.page_desktop(), "desktop")
        self.stack.add_named(self.page_extras(), "extras")
        self.stack.add_named(self.page_summary(), "summary")
        self.stack.add_named(self.page_progress(), "progress")

        self.back = Gtk.Button(label="_Back", use_underline=True)
        self.back.connect("clicked", self.on_back)
        a11y(self.back, "Back")
        self.next = Gtk.Button(label="_Next", use_underline=True)
        self.next.add_css_class("suggested-action")
        self.next.connect("clicked", self.on_next)
        a11y(self.next, "Next")

        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        bar.set_margin_top(12)
        bar.set_margin_bottom(12)
        bar.set_margin_start(12)
        bar.set_margin_end(12)
        bar.append(Gtk.Box(hexpand=True))
        bar.append(self.back)
        bar.append(self.next)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.append(self.stack)
        box.append(bar)
        self.set_child(box)

        self.show_page("welcome")

    # -- pages ----------------------------------------------------------

    def page_welcome(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(32)
        box.set_margin_bottom(32)
        box.set_margin_start(32)
        box.set_margin_end(32)
        box.append(heading("Welcome to barch"))
        box.append(body(
            "barch is a Linux system for blind and low-vision people. "
            "Every part of it is a choice. You choose the desktop, the screen "
            "reader and the extra programs. barch installs what you choose and "
            "nothing else."
        ))
        box.append(body(
            "The next pages ask for the disk, your user, the desktop, the "
            "screen reader and the extra programs. The last page shows your "
            "choices before anything is written."
        ))
        box.append(body(
            "Caution: the install erases everything on the disk you choose."
        ))
        return box

    def page_system(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        outer.set_margin_top(24)
        outer.set_margin_bottom(24)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        outer.append(heading("Disk and user"))

        grid = Gtk.Grid(row_spacing=10, column_spacing=12)
        grid.set_column_homogeneous(False)

        row = 0

        disk_label = Gtk.Label(label="_Disk", use_underline=True, xalign=0)
        self.disk_drop = Gtk.DropDown.new_from_strings(disks() or ["no disk found"])
        self.disk_drop.set_hexpand(True)
        disk_label.set_mnemonic_widget(self.disk_drop)
        a11y(self.disk_drop, "Disk")
        grid.attach(disk_label, 0, row, 1, 1)
        grid.attach(self.disk_drop, 1, row, 1, 1)
        row += 1

        host_label = Gtk.Label(label="_Host name", use_underline=True, xalign=0)
        self.host_entry = Gtk.Entry(text="barch")
        host_label.set_mnemonic_widget(self.host_entry)
        a11y(self.host_entry, "Host name")
        grid.attach(host_label, 0, row, 1, 1)
        grid.attach(self.host_entry, 1, row, 1, 1)
        row += 1

        user_label = Gtk.Label(label="_User name", use_underline=True, xalign=0)
        self.user_entry = Gtk.Entry(text="user")
        user_label.set_mnemonic_widget(self.user_entry)
        a11y(self.user_entry, "User name")
        grid.attach(user_label, 0, row, 1, 1)
        grid.attach(self.user_entry, 1, row, 1, 1)
        row += 1

        pass_label = Gtk.Label(label="_Password", use_underline=True, xalign=0)
        self.pass_entry = Gtk.Entry(visibility=False)
        self.pass_entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        pass_label.set_mnemonic_widget(self.pass_entry)
        a11y(self.pass_entry, "Password")
        grid.attach(pass_label, 0, row, 1, 1)
        grid.attach(self.pass_entry, 1, row, 1, 1)
        row += 1

        pass2_label = Gtk.Label(label="Pass_word again", use_underline=True, xalign=0)
        self.pass2_entry = Gtk.Entry(visibility=False)
        self.pass2_entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        pass2_label.set_mnemonic_widget(self.pass2_entry)
        a11y(self.pass2_entry, "Password again")
        grid.attach(pass2_label, 0, row, 1, 1)
        grid.attach(self.pass2_entry, 1, row, 1, 1)
        row += 1

        tz_label = Gtk.Label(label="Time _zone", use_underline=True, xalign=0)
        self.tz_entry = Gtk.Entry(text="UTC")
        tz_label.set_mnemonic_widget(self.tz_entry)
        a11y(self.tz_entry, "Time zone")
        grid.attach(tz_label, 0, row, 1, 1)
        grid.attach(self.tz_entry, 1, row, 1, 1)

        outer.append(grid)

        self.erase_check = Gtk.CheckButton(label="Erase everything on this disk")
        a11y(self.erase_check, "Erase everything on this disk")
        outer.append(self.erase_check)

        self.system_error = Gtk.Label(label="", xalign=0, wrap=True)
        self.system_error.add_css_class("error")
        outer.append(self.system_error)
        return outer

    def page_desktop(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        outer.set_margin_top(24)
        outer.set_margin_bottom(24)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        outer.append(heading("Desktop"))

        self.desk_gnome = Gtk.CheckButton(label="GNOME")
        self.desk_mate = Gtk.CheckButton(label="MATE")
        self.desk_none = Gtk.CheckButton(label="No desktop, text console only")
        self.desk_mate.set_group(self.desk_gnome)
        self.desk_none.set_group(self.desk_gnome)
        self.desk_mate.set_active(True)

        for button in (self.desk_gnome, self.desk_mate, self.desk_none):
            a11y(button, button.get_label())
            outer.append(button)

        outer.append(body(
            "MATE is an X11 desktop, and Linda works best there. GNOME 49 and "
            "later use Wayland only, so Linda needs the linda-keyd helper "
            "there. With no desktop you get a text console, which Fenrir speaks."
        ))
        return outer

    def page_extras(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        outer.set_margin_top(24)
        outer.set_margin_bottom(24)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        outer.append(heading("Screen reader and extra programs"))

        outer.append(body("Screen reader for the desktop"))
        self.sr_orca = Gtk.CheckButton(label="Orca (speaks at once)")
        self.sr_linda = Gtk.CheckButton(label="Linda (builds now, about 20 minutes)")
        self.sr_none = Gtk.CheckButton(label="No desktop screen reader")
        self.sr_linda.set_group(self.sr_orca)
        self.sr_none.set_group(self.sr_orca)
        self.sr_orca.set_active(True)
        for button in (self.sr_orca, self.sr_linda, self.sr_none):
            a11y(button, button.get_label())
            outer.append(button)

        outer.append(body(
            "Fenrir is always installed. It reads the text console, and it says "
            "at once whether your sound card works. Press Ctrl+Alt+F2 to reach "
            "the console."
        ))

        outer.append(Gtk.Separator())
        outer.append(body("Extra programs, each one optional"))

        self.aur_check = Gtk.CheckButton(label="AUR: install yay, the AUR helper")
        self.tt_check = Gtk.CheckButton(label="TeamTalk: install TeamTalk from the AUR")
        self.store_check = Gtk.CheckButton(label="Store: install barch-store")
        for button in (self.aur_check, self.tt_check, self.store_check):
            a11y(button, button.get_label())
            outer.append(button)

        def on_tt(button):
            if button.get_active():
                self.aur_check.set_active(True)

        self.tt_check.connect("toggled", on_tt)
        outer.append(body(
            "TeamTalk needs the AUR, so barch turns the AUR on with it. The "
            "store is a separate repository of scripts and package lists."
        ))
        return outer

    def page_summary(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        outer.set_margin_top(24)
        outer.set_margin_bottom(24)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        outer.append(heading("Your choices"))
        self.summary = Gtk.Label(label="", xalign=0, wrap=True, selectable=True)
        outer.append(self.summary)
        outer.append(body("Press Install to erase the disk and install barch."))
        self.summary_error = Gtk.Label(label="", xalign=0, wrap=True)
        self.summary_error.add_css_class("error")
        outer.append(self.summary_error)
        return outer

    def page_progress(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        outer.set_margin_top(24)
        outer.set_margin_bottom(24)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        outer.append(heading("Installing"))
        self.progress_spinner = Gtk.Spinner()
        outer.append(self.progress_spinner)

        self.log_view = Gtk.TextView(editable=False, monospace=True)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        a11y(self.log_view, "Installer output")
        scroller = Gtk.ScrolledWindow(vexpand=True)
        scroller.set_child(self.log_view)
        outer.append(scroller)
        return outer

    # -- navigation -----------------------------------------------------

    def selected_desktop(self):
        if self.desk_gnome.get_active():
            return "gnome"
        if self.desk_mate.get_active():
            return "mate"
        return "none"

    def selected_screenreader(self):
        if self.sr_linda.get_active():
            return "linda"
        if self.sr_orca.get_active():
            return "orca"
        return "none"

    def validate_system(self):
        chosen = self.disk_drop.get_selected()
        catalogue = disks()
        if not catalogue:
            self.system_error.set_text("No disk found. Add a disk and start again.")
            return False
        if not self.user_entry.get_text().strip():
            self.system_error.set_text("Write a user name.")
            return False
        if self.pass_entry.get_text() != self.pass2_entry.get_text():
            self.system_error.set_text("The two passwords are not the same.")
            return False
        if not self.pass_entry.get_text():
            self.system_error.set_text("Write a password.")
            return False
        if not self.erase_check.get_active():
            self.system_error.set_text("Tick the box that says the install erases the disk.")
            return False
        self.plan["BARCH_DISK"] = catalogue[chosen]
        self.system_error.set_text("")
        return True

    def collect(self):
        self.plan.update(
            {
                "BARCH_CONFIRM_ERASE": "yes" if self.erase_check.get_active() else "no",
                "BARCH_HOSTNAME": self.host_entry.get_text().strip(),
                "BARCH_TIMEZONE": self.tz_entry.get_text().strip(),
                "BARCH_USER": self.user_entry.get_text().strip(),
                "BARCH_USER_PASSWORD": self.pass_entry.get_text(),
                "BARCH_DESKTOP": self.selected_desktop(),
                "BARCH_SCREENREADER": self.selected_screenreader(),
                "BARCH_AUR": "yes" if self.aur_check.get_active() else "no",
                "BARCH_TEAMTALK": "yes" if self.tt_check.get_active() else "no",
                "BARCH_STORE": "yes" if self.store_check.get_active() else "no",
            }
        )

    def show_page(self, name):
        self.stack.set_visible_child_name(name)
        first = name in ("welcome", "progress")
        self.back.set_sensitive(not first)
        if name == "summary":
            self.next.set_label("_Install")
            self.next.set_sensitive(True)
            self.collect()
            self.summary.set_text(self.plan_text())
        else:
            self.next.set_label("_Next")
            self.next.set_sensitive(name != "progress")

    def plan_text(self):
        return (
            f"Disk: {self.plan.get('BARCH_DISK')} (all data on it is erased)\n"
            f"Host name: {self.plan.get('BARCH_HOSTNAME')}\n"
            f"User: {self.plan.get('BARCH_USER')}\n"
            f"Time zone: {self.plan.get('BARCH_TIMEZONE')}\n"
            f"Desktop: {self.plan.get('BARCH_DESKTOP')}\n"
            f"Screen reader: {self.plan.get('BARCH_SCREENREADER')}\n"
            f"AUR (yay): {self.plan.get('BARCH_AUR')}\n"
            f"TeamTalk: {self.plan.get('BARCH_TEAMTALK')}\n"
            f"Store: {self.plan.get('BARCH_STORE')}"
        )

    def on_back(self, _button):
        order = ["welcome", "system", "desktop", "extras", "summary"]
        current = self.stack.get_visible_child_name()
        if current in order:
            index = order.index(current)
            if index > 0:
                self.show_page(order[index - 1])

    def on_next(self, _button):
        current = self.stack.get_visible_child_name()
        if current == "system" and not self.validate_system():
            return
        if current == "summary":
            self.start_install()
            return
        order = ["welcome", "system", "desktop", "extras", "summary"]
        index = order.index(current)
        self.show_page(order[index + 1])

    # -- install --------------------------------------------------------

    def write_plan(self):
        lines = [f"{key}={value}\n" for key, value in self.plan.items()]
        fd = os.open(PLAN_PATH, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.writelines(lines)

    def append(self, text):
        buffer = self.log_view.get_buffer()
        buffer.insert(buffer.get_end_iter(), text + "\n")
        mark = buffer.create_mark(None, buffer.get_end_iter(), False)
        self.log_view.scroll_to_mark(mark, 0.0, True, 0.0, 0.0)
        return GLib.SOURCE_REMOVE

    def start_install(self):
        if not self.erase_check.get_active():
            self.summary_error.set_text("Tick the box that says the install erases the disk.")
            return
        if os.geteuid() != 0:
            self.summary_error.set_text("The installer must run as root.")
            return
        self.collect()
        try:
            self.write_plan()
        except OSError as error:
            self.summary_error.set_text(f"Cannot write the plan file: {error}")
            return

        self.summary_error.set_text("")
        self.show_page("progress")
        self.progress_spinner.start()

        command = ["bash", INSTALLER, "--plan", PLAN_PATH]
        try:
            process = subprocess.Popen(
                command,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
        except OSError as error:
            self.append(f"Cannot start the installer: {error}")
            self.finished(1)
            return

        threading.Thread(target=self.read_output, args=(process,), daemon=True).start()

    def read_output(self, process):
        for line in process.stdout:
            GLib.idle_add(self.append, line.rstrip("\n"))
        GLib.idle_add(self.finished, process.wait())

    def finished(self, code):
        self.progress_spinner.stop()
        if code == 0:
            self.append("\nThe install is complete. Remove the live medium and reboot.")
        else:
            self.append(f"\nThe install stopped with code {code}. The message above says why.")
        self.next.set_sensitive(False)
        self.back.set_sensitive(False)
        return GLib.SOURCE_REMOVE


def main():
    os.environ.setdefault("GTK_A11Y", "atspi")
    return Installer().run(sys.argv)


if __name__ == "__main__":
    sys.exit(main())
