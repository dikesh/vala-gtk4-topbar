using Gtk;
using Gdk;

namespace Topbar {

  private class BtDeviceBox : Box {
    public BtDeviceBox (string device_name = "", string icon_name = "") {
      Object (spacing: device_name == "" ? 0 : 4);
      append (new Image.from_icon_name (icon_name));
      append (new Label (device_name));
    }
  }

  private class Bluetooth : Box {
    private BluetoothService bt;
    private ulong handler_id = 0;

    public Bluetooth () {
      set_tooltip_text ("Left click to open launcher\nRight click to toggle power");
      set_css_classes ({ "bar-section", "bluetooth" });
      set_cursor_from_name ("pointer");

      bt = BluetoothService.get_default ();
      handler_id = bt.updated.connect (() => render (bt));
      render (bt);

      var click = new GestureClick ();
      click.set_button (0);
      click.pressed.connect ((gesture, n_press, x, y) => {
        var btn_clicked = gesture.get_current_button ();
        if (btn_clicked == BUTTON_PRIMARY)Utils.launch_bluetooth_menu ();
        else if (btn_clicked == BUTTON_SECONDARY)bt.toggle_power ();
      });
      add_controller (click);
    }

    public override void unroot () {
      if (handler_id != 0) {
        bt.disconnect (handler_id);
        handler_id = 0;
      }
      base.unroot ();
    }

    private void render (BluetoothService bt) {
      remove_all_children ();
      if (!bt.powered)append (new BtDeviceBox ("", "topbar-bluetooth-disabled-symbolic"));
      else if (bt.devices.size == 0)append (new BtDeviceBox ("", "topbar-bluetooth-active-symbolic"));
      else {
        foreach (var device in bt.devices.values) {
          append (new BtDeviceBox (device.name, "topbar-bluetooth-connected-symbolic"));
        }
      }
      spacing = (!bt.powered || bt.devices.size == 0) ? 0 : 4;
    }

    private void remove_all_children () {
      var child = get_first_child ();
      while (child != null) {
        remove (child);
        child = get_first_child ();
      }
    }
  }

  private class Volume : Box {

    private VolumeService volume;
    private ulong speaker_handler_id = 0;
    private ulong mic_handler_id = 0;
    private Image mic_icon;
    private Box mic_box;

    public Volume () {
      Object (spacing: 4);
      set_css_classes ({ "bar-section", "volume" });

      volume = VolumeService.get_default ();

      // Speaker control
      var speaker_box = new Box (Orientation.HORIZONTAL, 4) {
        tooltip_text = "Scroll to change volume\nLeft Click to toggle mute"
      };
      speaker_box.add_css_class ("audio-control");
      speaker_box.set_cursor_from_name ("pointer");

      var icon = new Image.from_icon_name ("topbar-" + volume.icon_name);
      var label = new Label (@"$(volume.level)%");
      speaker_box.append (icon);
      speaker_box.append (label);

      speaker_handler_id = volume.updated.connect ((level, icon_name) => {
        icon.icon_name = "topbar-" + icon_name;
        label.label = @"$(level)%";
      });

      var click_gesture = new GestureClick ();
      click_gesture.set_button (BUTTON_PRIMARY);
      click_gesture.pressed.connect (() => volume.toggle_volume_mute.begin ());

      var scroll_gesture = new EventControllerScroll (EventControllerScrollFlags.VERTICAL);
      scroll_gesture.scroll.connect ((dx, dy) => {
        if (dy < 0)volume.update_volume_level.begin (true);
        else if (dy > 0)volume.update_volume_level.begin (false);
        return true;
      });

      speaker_box.add_controller (click_gesture);
      speaker_box.add_controller (scroll_gesture);

      // Divider
      var divider = new Separator (Orientation.VERTICAL) { valign = Align.CENTER };
      divider.add_css_class ("audio-divider");

      // Microphone control
      mic_box = new Box (Orientation.HORIZONTAL, 0);
      mic_box.set_css_classes ({ "audio-control", "mic-control" });
      mic_box.set_cursor_from_name ("pointer");

      mic_icon = new Image ();
      mic_box.append (mic_icon);

      update_mic (volume.mic_level, volume.mic_is_muted, volume.mic_icon_name);
      mic_handler_id = volume.mic_updated.connect (update_mic);

      var mic_click = new GestureClick ();
      mic_click.set_button (BUTTON_PRIMARY);
      mic_click.pressed.connect (() => volume.toggle_mic_mute.begin ());

      var mic_scroll = new EventControllerScroll (EventControllerScrollFlags.VERTICAL);
      mic_scroll.scroll.connect ((dx, dy) => {
        if (dy < 0)volume.update_mic_level.begin (true);
        else if (dy > 0)volume.update_mic_level.begin (false);
        return true;
      });

      mic_box.add_controller (mic_click);
      mic_box.add_controller (mic_scroll);

      append (speaker_box);
      append (divider);
      append (mic_box);
    }

    public override void unroot () {
      if (speaker_handler_id != 0) {
        volume.disconnect (speaker_handler_id);
        speaker_handler_id = 0;
      }
      if (mic_handler_id != 0) {
        volume.disconnect (mic_handler_id);
        mic_handler_id = 0;
      }
      base.unroot ();
    }

    private void update_mic (int level, bool is_muted, string icon_name) {
      mic_icon.icon_name = "topbar-" + icon_name;
      if (is_muted)mic_box.add_css_class ("muted");
      else mic_box.remove_css_class ("muted");

      var status = is_muted ? @"Muted ($level%)" : @"$level%";
      mic_box.tooltip_text = @"Mic: $status\nScroll to change mic volume\nLeft Click to toggle mute";
    }
  }

  private class Wifi : Box {
    private WifiService wifi;
    private ulong handler_id = 0;
    Image icon;
    Label label;

    public Wifi () {
      Object (spacing: 4, tooltip_text: "Click to open NetworkManager TUI");
      set_css_classes ({ "bar-section", "network" });
      set_cursor_from_name ("pointer");

      wifi = WifiService.get_default ();

      icon = new Image.from_icon_name ("topbar-" + wifi.icon_name);
      label = new Label (wifi.ssid);

      append (icon);
      append (label);

      handler_id = wifi.updated.connect (() => {
        icon.icon_name = "topbar-" + wifi.icon_name;
        label.label = wifi.ssid;
      });

      var click_gesture = new GestureClick ();
      click_gesture.pressed.connect (Utils.launch_wifi_menu);
      add_controller (click_gesture);
    }

    public override void unroot () {
      if (handler_id != 0) {
        wifi.disconnect (handler_id);
        handler_id = 0;
      }
      base.unroot ();
    }
  }

  private class Battery : Box {

    private BatteryService ? battery = null;
    private ulong handler_id = 0;
    Image icon;
    Label label;

    public Battery () {
      Object (spacing: 4);
      set_css_classes ({ "bar-section", "battery" });

      icon = new Gtk.Image ();
      label = new Gtk.Label ("");

      append (icon);
      append (label);

      try {
        battery = BatteryService.get_default ();
        handler_id = battery.updated.connect (() => update (battery));
        update (battery);
      } catch (Error e) {
        warning ("Error: %s".printf (e.message));
      }
    }

    public override void unroot () {
      if (battery != null && handler_id != 0) {
        battery.disconnect (handler_id);
        handler_id = 0;
      }
      base.unroot ();
    }

    private void update (BatteryService battery) {
      icon.set_from_icon_name ("topbar-" + battery.battery_icon_name);
      label.set_text ("%d%%".printf (battery.percentage));
    }
  }


  private class PowerMenu : Button {

    public PowerMenu () {
      set_css_classes ({ "bar-section", "power" });
      set_cursor_from_name ("pointer");
      set_tooltip_text ("Click to open Power Menu");
      child = new Image.from_icon_name ("topbar-system-shutdown-symbolic");
      clicked.connect (Utils.launch_power_menu);
    }
  }

  public class BarRight : Gtk.Box {

    public BarRight () {
      Object (spacing: 16);
      append (new Bluetooth ());
      append (new Volume ());
      append (new Wifi ());
      append (new Battery ());
      append (new SystemTray ());
      append (new PowerMenu ());
    }
  }
}
