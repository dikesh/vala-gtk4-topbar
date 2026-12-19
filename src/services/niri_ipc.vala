using Gee;
using Json;

namespace Topbar {

  // -------------------- Niri Window ----------------------------
  public class NiriWindow : GLib.Object {
    public int id;
    public int workspace_id;
    public string app_id;

    public NiriWindow (Json.Object window) {
      id = (int) window.get_int_member ("id");
      workspace_id = (int) window.get_int_member ("workspace_id");
      app_id = window.get_string_member ("app_id");
    }
  }

  // -------------------- Niri Workspace ----------------------------
  public class NiriWorkspace : GLib.Object {
    public int id;
    public int idx;
    public string output;
    public bool is_active;
    public bool is_focused;

    public NiriWorkspace (Json.Object workspace) {
      id = (int) workspace.get_int_member ("id");
      idx = (int) workspace.get_int_member ("idx");
      output = workspace.get_string_member ("output");
      is_active = (bool) workspace.get_boolean_member ("is_active");
      is_focused = (bool) workspace.get_boolean_member ("is_focused");
    }
  }

  // -------------------- Niri IPC ----------------------------
  public class NiriIPC : GLib.Object {

    private static NiriIPC ? instance = null;

    private DataInputStream input_stream;
    private Json.Parser parser;

    public HashMap<int, NiriWorkspace> niri_workspaces;
    public HashMap<int, NiriWindow> niri_windows;

    public signal void workspaces_changed ();
    public signal void workspace_focus_changed (int workspace_id, bool focused);
    public signal void windows_changed ();
    public signal void window_closed (int window_id);
    public signal void disconnected ();

    public static NiriIPC get_default () throws Error {
      if (instance == null)instance = new NiriIPC ();
      return instance;
    }

    private static SocketConnection get_socket_connection () throws Error {
      string ? path = Environment.get_variable ("NIRI_SOCKET");
      if (path == null)throw new IOError.NOT_FOUND ("NIRI_SOCKET not set");

      return new SocketClient ().connect (new UnixSocketAddress (path), null);
    }

    private NiriIPC () throws Error {

      var conn = get_socket_connection ();
      input_stream = new DataInputStream (conn.input_stream);
      var output_stream = new DataOutputStream (conn.output_stream);

      // Request event stream
      output_stream.put_string ("\"EventStream\"\n");
      output_stream.flush ();

      // Init tables
      niri_workspaces = new HashMap<int, NiriWorkspace>();
      niri_windows = new HashMap<int, NiriWindow>();

      // Parser
      parser = new Json.Parser ();

      // Start async read loop
      read_next_line ();
    }

    private void read_next_line () {
      input_stream.read_line_async.begin (Priority.DEFAULT, null, (obj, res) => {
        try {
          string ? line = input_stream.read_line_async.end (res);
          if (line == null) {
            disconnected ();
            return;
          }

          handle_line (line);

          // Schedule next read
          read_next_line ();
        } catch (Error e) {
          warning ("IPC read error: %s", e.message);
          disconnected ();
        }
      });
    }

    private void handle_line (string line) {
      try {
        parser.load_from_data (line, -1);

        var root = parser.get_root ();
        if (root.get_node_type () != Json.NodeType.OBJECT)return;

        var msg = root.get_object ();
        if (msg == null)return;

        if (msg.has_member ("WorkspacesChanged")) {
          on_workspaces_changed (msg);
        } else if (msg.has_member ("WorkspaceActivated")) {
          on_workspace_activated (msg);
        } else if (msg.has_member ("WindowsChanged")) {
          on_windows_changed (msg);
        } else if (msg.has_member ("WindowOpenedOrChanged")) {
          on_window_opened_or_changed (msg);
        } else if (msg.has_member ("WindowClosed")) {
          on_window_closed (msg);
        }
      } catch (Error e) {
        warning ("Failed to parse IPC message: %s", e.message);
      }
    }

    private void on_workspaces_changed (Json.Object msg) {
      // Get array of workspaces
      var workspaces = msg.get_object_member ("WorkspacesChanged").get_array_member ("workspaces");
      if (workspaces == null)return;

      // Remove all workspaces and replace with new ones
      niri_workspaces.clear ();

      workspaces.foreach_element ((arr, idx, element) => {
        var ws_obj = element.get_object ();
        var ws_id = (int) ws_obj.get_int_member ("id");
        niri_workspaces.set (ws_id, new NiriWorkspace (ws_obj));
      });

      workspaces_changed ();
    }

    private void on_workspace_activated (Json.Object msg) {
      var activated = msg.get_object_member ("WorkspaceActivated");
      var workspace_id = (int) activated.get_int_member ("id");
      var focused = activated.has_member ("focused") ? activated.get_boolean_member ("focused") : true;

      var activated_ws = niri_workspaces.get (workspace_id);
      string ? activated_output = activated_ws != null ? activated_ws.output : null;

      foreach (var niri_ws in niri_workspaces.values) {
        if (focused)niri_ws.is_focused = niri_ws.id == workspace_id;
        if (activated_output != null && niri_ws.output == activated_output)
          niri_ws.is_active = niri_ws.id == workspace_id;
      }

      workspace_focus_changed (workspace_id, focused);
    }

    private void on_windows_changed (Json.Object msg) {
      // Get array of windows
      var windows = msg.get_object_member ("WindowsChanged").get_array_member ("windows");

      // Remove all windows if exists
      niri_windows.clear ();

      windows.foreach_element ((arr, idx, element) => {
        var win_obj = element.get_object ();
        var win_id = (int) win_obj.get_int_member ("id");
        niri_windows.set (win_id, new NiriWindow (win_obj));
      });

      windows_changed ();
    }

    private void on_window_opened_or_changed (Json.Object msg) {
      var win_obj = msg.get_object_member ("WindowOpenedOrChanged").get_object_member ("window");
      var win_id = (int) win_obj.get_int_member ("id");

      niri_windows.set (win_id, new NiriWindow (win_obj));

      windows_changed ();
    }

    private void on_window_closed (Json.Object msg) {
      var window_id = (int) msg.get_object_member ("WindowClosed").get_int_member ("id");
      niri_windows.unset (window_id);
      window_closed (window_id);
    }

    public static void run_action (Json.Object action) {
      try {
        var cmd_conn = get_socket_connection ();
        var cmd_output = new DataOutputStream (cmd_conn.output_stream);

        var root = new Json.Object ();
        root.set_object_member ("Action", action);

        var generator = new Json.Generator ();
        var node = new Json.Node (Json.NodeType.OBJECT);
        node.set_object (root);
        generator.set_root (node);
        generator.pretty = false;

        cmd_output.put_string (generator.to_data (null) + "\n");
        cmd_output.flush ();

        cmd_conn.close ();
      } catch (Error e) {
        warning ("Failed to run action: %s", e.message);
      }
    }

    public static void focus_workspace (int workspace_id) {
      var action = new Json.Object ();
      var focus_workspace = new Json.Object ();
      var reference = new Json.Object ();

      reference.set_int_member ("Id", workspace_id);
      focus_workspace.set_object_member ("reference", reference);
      action.set_object_member ("FocusWorkspace", focus_workspace);

      run_action (action);
    }

    public static void cycle_windows (int workspace_id, bool is_up) {
      var action = new Json.Object ();
      var empty_object = new Json.Object ();
      action.set_object_member (is_up ? "FocusColumnLeft" : "FocusColumnRight", empty_object);

      run_action (action);
    }

    public void toggle_overview () {
      var action = new Json.Object ();
      action.set_object_member ("ToggleOverview", new Json.Object ());

      run_action (action);
    }
  }
}
