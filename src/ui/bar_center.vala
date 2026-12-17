using Gtk;

namespace Topbar {

  // --------------------- DateTime Service --------------------------
  private class DateTimeService : Object {

    private static DateTimeService ? instance = null;

    private bool show_utc = false;
    private string date;
    private string time;

    public signal void date_updated (string date);
    public signal void time_updated (string time);

    public string current_date { get {
                                   return date;
                                 } }
    public string current_time { get {
                                   return time;
                                 } }

    public static DateTimeService get_default () {
      if (instance == null)instance = new DateTimeService ();
      return instance;
    }

    private DateTimeService () {
      update ();

      Timeout.add_seconds (1, () => {
        update ();
        return true;
      });
    }

    private void update () {
      var curr_datetime = show_utc ? new DateTime.now_utc () : new DateTime.now_local ();

      // Time changes every tick
      time = curr_datetime.format ("%T");
      time_updated (time);

      // Date only changes at midnight
      var curr_date = curr_datetime.format ("%a %d %b %Y");

      if (date != curr_date) {
        date = curr_date;
        date_updated (date);
      }
    }

    public void toggle_show_utc () {
      show_utc = !show_utc;
      update ();
    }
  }

  // --------------------- Time Widget --------------------------
  private class TimeWidget : Box {
    private DateTimeService dt_service;
    private ulong time_handler_id = 0;

    public TimeWidget () {
      Object (spacing: 8, tooltip_text: "Click to toggle between Local and UTC time");

      dt_service = DateTimeService.get_default ();

      var time_button = new Button.with_label (dt_service.current_time);
      time_button.set_cursor_from_name ("pointer");
      append (time_button);

      time_handler_id = dt_service.time_updated.connect (time => time_button.set_label (time));
      time_button.clicked.connect (dt_service.toggle_show_utc);
    }

    public override void unroot () {
      if (time_handler_id != 0) {
        dt_service.disconnect (time_handler_id);
        time_handler_id = 0;
      }
      base.unroot ();
    }
  }

  // --------------------- Date Widget --------------------------
  private class DateWidget : Box {

    private DateTimeService dt_service;
    private ulong date_handler_id = 0;
    private Popover ? calendar_popover = null;
    private Gtk.Window ? keyboard_window = null;
    private GtkLayerShell.KeyboardMode previous_keyboard_mode = GtkLayerShell.KeyboardMode.NONE;

    public DateWidget () {
      Object (spacing: 8, tooltip_text: "Click to show / hide calendar");

      // Add children
      dt_service = DateTimeService.get_default ();

      var date_button = new Button.with_label (dt_service.current_date);
      date_button.set_cursor_from_name ("pointer");
      append (date_button);

      // Update date button label
      date_handler_id = dt_service.date_updated.connect (date => date_button.set_label (date));

      // Show / Hide Popover
      date_button.clicked.connect (() => {
        if (calendar_popover != null) {
          dismiss_calendar ();
          return;
        }
        show_calendar ();
      });
    }

    public override void unroot () {
      if (date_handler_id != 0) {
        dt_service.disconnect (date_handler_id);
        date_handler_id = 0;
      }
      dismiss_calendar ();
      base.unroot ();
    }

    private void show_calendar () {
      var calendar = new Calendar () {
        height_request = 450, width_request = 450, css_classes = { "calendar-container" }
      };

      calendar_popover = new Popover () {
        has_arrow = false, autohide = true, focusable = true
      };
      calendar_popover.set_child (calendar);
      calendar_popover.set_position (PositionType.BOTTOM);
      calendar_popover.set_offset (0, 12);
      calendar_popover.set_parent (this);

      var window = get_root () as Gtk.Window;
      if (window != null && GtkLayerShell.is_layer_window (window)) {
        keyboard_window = window;
        previous_keyboard_mode = GtkLayerShell.get_keyboard_mode (window);
        GtkLayerShell.set_keyboard_mode (window, GtkLayerShell.KeyboardMode.ON_DEMAND);
      }

      calendar_popover.closed.connect (dismiss_calendar);
      calendar_popover.popup ();
    }

    private void dismiss_calendar () {
      var old_popover = calendar_popover;
      calendar_popover = null;
      if (old_popover != null) {
        old_popover.closed.disconnect (dismiss_calendar);
        old_popover.popdown ();
        old_popover.unparent ();
      }
      if (keyboard_window != null) {
        GtkLayerShell.set_keyboard_mode (keyboard_window, previous_keyboard_mode);
        keyboard_window = null;
      }
    }
  }


  public class BarCenter : Box {

    public BarCenter () {
      // Init
      Object (spacing: 8);
      set_css_classes ({ "bar-section", "clock" });

      // Add Children
      append (new TimeWidget ());
      append (new DateWidget ());
    }
  }
}
