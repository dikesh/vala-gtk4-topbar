using Gtk;
using GtkLayerShell;

namespace Topbar {

  public class VolumeOSD : Window {

    private DrawingArea tank;
    private Box container;
    private Image icon;
    private Label level_label;

    private double displayed_fraction = 0.0;
    private double target_fraction = 0.0;
    private double wave_phase = 0.0;
    private double slosh_amp = 0.0;
    private int64 last_frame_us = 0;
    private bool is_muted = false;
    private uint tick_id = 0;
    private uint timeout_id = 0;

    private static VolumeOSD ? instance;

    public static VolumeOSD get_default () {
      if (instance == null)instance = new VolumeOSD ();
      return instance;
    }

    private VolumeOSD () {
      Object (decorated : false, resizable: false, focusable: false);

      set_css_classes ({ "volume-osd-window" });

      GtkLayerShell.init_for_window (this);
      GtkLayerShell.set_layer (this, GtkLayerShell.Layer.OVERLAY);
      GtkLayerShell.set_anchor (this, GtkLayerShell.Edge.RIGHT, true);
      GtkLayerShell.set_exclusive_zone (this, -1);
      GtkLayerShell.set_keyboard_mode (this, GtkLayerShell.KeyboardMode.NONE);

      // Vertical pill card
      container = new Box (Orientation.VERTICAL, 10);
      container.add_css_class ("volume-osd-container");
      container.set_halign (Align.CENTER);
      container.set_valign (Align.CENTER);

      level_label = new Label ("0%");
      level_label.add_css_class ("volume-osd-label");

      // Liquid-filled vertical capsule
      tank = new DrawingArea ();
      tank.set_content_width (48);
      tank.set_content_height (148);
      tank.set_halign (Align.CENTER);
      tank.set_draw_func (draw_liquid);

      icon = new Image ();
      icon.set_pixel_size (20);
      icon.add_css_class ("volume-osd-icon");

      container.append (level_label);
      container.append (tank);
      container.append (icon);

      set_child (container);
      set_visible (false);
    }

    private void capsule_path (Cairo.Context cr, double x, double y, double w, double h) {
      double r = double.min (w, h) / 2.0;
      cr.new_sub_path ();
      cr.arc (x + w - r, y + r, r, -Math.PI / 2.0, 0);
      cr.arc (x + w - r, y + h - r, r, 0, Math.PI / 2.0);
      cr.arc (x + r, y + h - r, r, Math.PI / 2.0, Math.PI);
      cr.arc (x + r, y + r, r, Math.PI, 1.5 * Math.PI);
      cr.close_path ();
    }

    private void wave_fill_path (Cairo.Context cr, double w, double h, double base_y,
                                 double amp, double phase, double freq) {
      cr.new_path ();
      cr.move_to (0, h);
      cr.line_to (0, base_y + Math.sin (phase) * amp);

      int steps = 24;
      for (int i = 1; i <= steps; i++) {
        double t = (double) i / steps;
        double x = t * w;
        double y = base_y + Math.sin (t * freq * 2.0 * Math.PI + phase) * amp;
        cr.line_to (x, y);
      }

      cr.line_to (w, h);
      cr.close_path ();
    }

    private void draw_liquid (DrawingArea area, Cairo.Context cr, int width, int height) {
      double w = (double) width;
      double h = (double) height;
      double pad = 1.0;

      // Clip everything inside the vertical pill tank
      cr.save ();
      capsule_path (cr, pad, pad, w - 2.0 * pad, h - 2.0 * pad);
      cr.clip ();

      // Recessed tank background (Catppuccin Mocha Surface0 #313244)
      var bg_grad = new Cairo.Pattern.linear (0, 0, w, 0);
      bg_grad.add_color_stop_rgba (0.0, 0x26 / 255.0, 0x27 / 255.0, 0x38 / 255.0, 1.0);
      bg_grad.add_color_stop_rgba (0.5, 0x31 / 255.0, 0x32 / 255.0, 0x44 / 255.0, 1.0);
      bg_grad.add_color_stop_rgba (1.0, 0x28 / 255.0, 0x29 / 255.0, 0x3a / 255.0, 1.0);
      cr.set_source (bg_grad);
      cr.rectangle (0, 0, w, h);
      cr.fill ();

      double fraction = displayed_fraction.clamp (0.0, 1.0);
      if (fraction > 0.002) {
        double base_y = h * (1.0 - fraction);

        // Taper wave amplitude near 0% and 100% so empty/full states sit flush
        double edge_taper = Math.sin (fraction * Math.PI);
        double base_amp = is_muted ? 0.6 : 2.6;
        double amp = (base_amp + slosh_amp) * edge_taper;

        // Back wave (slower, phase-shifted for fluid depth)
        wave_fill_path (cr, w, h, base_y - 1.5 * edge_taper, amp * 0.85,
                        -wave_phase * 0.85 + 1.8, 0.95);
        if (is_muted) {
          cr.set_source_rgba (0x58 / 255.0, 0x5b / 255.0, 0x70 / 255.0, 0.55);
        } else {
          cr.set_source_rgba (0xcb / 255.0, 0xa6 / 255.0, 0xf7 / 255.0, 0.42);
        }
        cr.fill ();

        // Front liquid body (Mauve -> Sky gradient, or Overlay0 when muted)
        wave_fill_path (cr, w, h, base_y, amp, wave_phase, 1.05);
        if (is_muted) {
          var muted_grad = new Cairo.Pattern.linear (0, base_y, 0, h);
          muted_grad.add_color_stop_rgba (0.0, 0x6c / 255.0, 0x70 / 255.0, 0x86 / 255.0, 0.92);
          muted_grad.add_color_stop_rgba (1.0, 0x58 / 255.0, 0x5b / 255.0, 0x70 / 255.0, 0.96);
          cr.set_source (muted_grad);
        } else {
          var liq_grad = new Cairo.Pattern.linear (0, 0, 0, h);
          liq_grad.add_color_stop_rgba (0.0, 0x89 / 255.0, 0xdc / 255.0, 0xeb / 255.0, 1.0);
          liq_grad.add_color_stop_rgba (1.0, 0xcb / 255.0, 0xa6 / 255.0, 0xf7 / 255.0, 1.0);
          cr.set_source (liq_grad);
        }
        cr.fill ();

        // Meniscus specular highlight along front wave crest
        if (!is_muted && edge_taper > 0.05) {
          cr.new_path ();
          int steps = 24;
          for (int i = 0; i <= steps; i++) {
            double t = (double) i / steps;
            double x = t * w;
            double y = base_y + Math.sin (t * 1.05 * 2.0 * Math.PI + wave_phase) * amp;
            if (i == 0)cr.move_to (x, y);
            else cr.line_to (x, y);
          }
          cr.set_line_width (1.2);
          cr.set_source_rgba (0xcd / 255.0, 0xd6 / 255.0, 0xf4 / 255.0, 0.45);
          cr.stroke ();
        }
      }

      // Subtle vertical glass sheen along left side
      var sheen = new Cairo.Pattern.linear (0, 0, w * 0.45, 0);
      sheen.add_color_stop_rgba (0.0, 0xcd / 255.0, 0xd6 / 255.0, 0xf4 / 255.0, 0.09);
      sheen.add_color_stop_rgba (1.0, 0xcd / 255.0, 0xd6 / 255.0, 0xf4 / 255.0, 0.0);
      cr.set_source (sheen);
      cr.rectangle (0, 0, w * 0.45, h);
      cr.fill ();

      cr.restore ();

      // Crisp pill rim border
      capsule_path (cr, pad, pad, w - 2.0 * pad, h - 2.0 * pad);
      cr.set_line_width (1.0);
      cr.set_source_rgba (0x45 / 255.0, 0x47 / 255.0, 0x5a / 255.0, 0.9);
      cr.stroke ();
    }

    public void show_volume (int level, string icon_name) {
      is_muted = (icon_name == "audio-volume-muted-symbolic");
      double next_target = (level / 100.0).clamp (0.0, 1.0);

      // Add a tactile slosh impulse proportional to the level jump
      double jump = Math.fabs (next_target - target_fraction);
      target_fraction = next_target;

      icon.set_from_icon_name ("topbar-" + icon_name);
      level_label.set_text (@"$level%");

      if (is_muted)container.add_css_class ("muted");
      else container.remove_css_class ("muted");

      if (!get_visible ()) {
        displayed_fraction = target_fraction;
        slosh_amp = is_muted ? 0.0 : 2.2;
        last_frame_us = 0;
        set_visible (true);
      } else if (!is_muted) {
        slosh_amp = double.min (5.5, slosh_amp + 1.8 + jump * 14.0);
      }

      start_animation ();
      tank.queue_draw ();
      restart_timeout ();
    }

    private void start_animation () {
      if (tick_id != 0)return;

      tick_id = tank.add_tick_callback ((widget, frame_clock) => {
        int64 now_us = frame_clock.get_frame_time ();
        double dt = last_frame_us == 0 ? 0.016 : ((now_us - last_frame_us) / 1000000.0).clamp (0.001, 0.05);
        last_frame_us = now_us;

        // Smooth level easing + fluid wave motion + slosh damping
        double diff = target_fraction - displayed_fraction;
        if (Math.fabs (diff) < 0.001)displayed_fraction = target_fraction;
        else displayed_fraction += diff * (1.0 - Math.exp (-14.0 * dt));

        double speed = is_muted ? 1.2 : 4.2;
        wave_phase = (wave_phase + speed * dt) % (2.0 * Math.PI * 100.0);
        slosh_amp *= Math.exp (-3.5 * dt);
        if (slosh_amp < 0.02)slosh_amp = 0.0;

        tank.queue_draw ();
        return Source.CONTINUE;
      });
    }

    private void stop_animation () {
      if (tick_id != 0) {
        tank.remove_tick_callback (tick_id);
        tick_id = 0;
      }
      last_frame_us = 0;
      slosh_amp = 0.0;
    }

    private void restart_timeout () {
      if (timeout_id != 0)Source.remove (timeout_id);

      timeout_id = Timeout.add (1500, () => {
        stop_animation ();
        set_visible (false);
        timeout_id = 0;
        return Source.REMOVE;
      });
    }
  }

}

