using Gtk;

namespace Topbar {

  // -------------- Apps ----------------
  private class Apps : Button {

    public Apps () {
      Object (tooltip_text: "Apps Menu");
      set_css_classes ({ "bar-section", "apps" });
      set_cursor_from_name ("pointer");
      child = new Image.from_icon_name ("topbar-apps-symbolic");
      clicked.connect (Utils.launch_apps);
    }
  }

  // -------------- Color Picker ----------------
  private class ColorPicker : Button {

    public ColorPicker () {
      set_css_classes ({ "tool-button" });
      set_cursor_from_name ("pointer");
      set_tooltip_text ("Color Picker");
      child = new Image.from_icon_name ("topbar-color-picker-symbolic");
      clicked.connect (Utils.launch_color_picker);
    }
  }

  // -------------- Screen Recorder ----------------
  private class ScreenRec : Button {

    const string icon_recording_on = "topbar-record-desktop-indicator-recording-symbolic";
    const string icon_recording_off = "topbar-record-desktop-indicator-symbolic";

    private ScreenRecordService rec_service;
    private ulong toggled_handler_id = 0;

    public ScreenRec () {
      set_css_classes ({ "tool-button" });
      set_cursor_from_name ("pointer");
      set_tooltip_text ("Screen Recorder");
      // Get recording service
      rec_service = ScreenRecordService.get_default ();

      // Seed from current state; recording_toggled only fires on change.
      var recording_icon = new Image.from_icon_name (
        rec_service.is_recording ? icon_recording_on : icon_recording_off);
      child = recording_icon;

      // Toggle on click
      clicked.connect (rec_service.toggle_recording);

      toggled_handler_id = rec_service.recording_toggled.connect ((is_recording) => {
        recording_icon.set_from_icon_name (is_recording ? icon_recording_on : icon_recording_off);
      });
    }

    public override void unroot () {
      if (toggled_handler_id != 0) {
        rec_service.disconnect (toggled_handler_id);
        toggled_handler_id = 0;
      }
      base.unroot ();
    }
  }


  // -------------- Screenshot ----------------
  private class Screenshot : Button {

    public Screenshot () {
      set_css_classes ({ "tool-button" });
      set_cursor_from_name ("pointer");
      set_tooltip_text ("Screenshot");
      child = new Image.from_icon_name ("topbar-screenshot-symbolic");
      clicked.connect (Utils.launch_screenshot);
    }
  }

  // -------------- Tools ----------------
  private class Tools : Box {

    private const string icon_collapsed = "topbar-tools-filled-symbolic";
    private const string icon_expanded = "topbar-tools-symbolic";

    private Revealer revealer;

    public Tools () {
      set_css_classes ({ "bar-section", "tools" });
      var btn = new ToggleButton () {
        css_classes = { "tool-button", "tools-toggle" }, tooltip_text = "Show tools"
      };
      btn.set_cursor_from_name ("pointer");
      var icon = new Image.from_icon_name (icon_collapsed);
      btn.child = icon;

      unowned ToggleButton toggle = btn;
      btn.toggled.connect (() => {
        if (toggle.active && revealer == null)set_revealer ();
        revealer.reveal_child = toggle.active;
        toggle.tooltip_text = toggle.active ? "Hide tools" : "Show tools";
        icon.set_from_icon_name (toggle.active ? icon_expanded : icon_collapsed);
      });

      append (btn);
    }

    private void set_revealer () {
      var revealer_child = new Box (Orientation.HORIZONTAL, 8);
      var divider = new Separator (Orientation.VERTICAL) { valign = Align.CENTER };
      divider.add_css_class ("tools-divider");
      revealer_child.append (divider);
      revealer_child.append (new ScreenRec ());
      revealer_child.append (new Screenshot ());
      revealer_child.append (new ColorPicker ());

      revealer = new Revealer ();
      revealer.child = revealer_child;
      revealer.set_transition_duration (500);
      revealer.set_transition_type (RevealerTransitionType.SWING_RIGHT);

      append (revealer);

      revealer.notify["child-revealed"].connect (() => {
        if (!revealer.child_revealed) {
          remove (revealer);
          revealer = null;
        }
      });
    }
  }

  // -------------- BarLeft ----------------
  public class BarLeft : Gtk.Box {

    public BarLeft (Gdk.Monitor monitor) {
      Object (spacing: 16);
      append (new SystemResources ());
      append (new Apps ());
      append (new Tools ());
      append (new NiriWorkspaces (monitor));
    }
  }
}
