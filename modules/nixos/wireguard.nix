{
  flake.modules.nixos.laptop =
    { pkgs, lib, ... }:
    let
      stateDir = "/var/lib/wireguard";
      stateFile = "${stateDir}/mode";

      mkTunnel = allowedIPs: {
        autostart = false;
        privateKeyFile = "/etc/wireguard/laptop_private.key";
        address = [ "10.0.0.2/24" ];
        dns = [ "10.0.0.1" ];
        peers = [
          {
            publicKey = "9vUv6DatrJehz5rlYTo81CgP6bd5eK5TykhBNBRDYFg=";
            inherit allowedIPs;
            endpoint = "home.rodalc.eu:51169";
            persistentKeepalive = 25;
          }
        ];
      };
    in
    {
      networking.wg-quick.interfaces = {
        wg-split = mkTunnel [ "10.0.0.0/24" ];
        wg-full = mkTunnel [
          "0.0.0.0/0"
          "::/0"
        ];
      };

      # Only one tunnel may be up at a time; starting one stops the other.
      systemd.services.wg-quick-wg-split.conflicts = [ "wg-quick-wg-full.service" ];
      systemd.services.wg-quick-wg-full.conflicts = [ "wg-quick-wg-split.service" ];

      # Group-writable so wg-mode works from waybar/wofi without root.
      systemd.tmpfiles.rules = [
        "d ${stateDir} 0775 root wheel -"
        "f ${stateFile} 0664 root wheel - split"
      ];

      systemd.services.wg-mode-restore = {
        description = "Restore last used WireGuard mode";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig.Type = "oneshot";
        script = ''
          mode=$(cat ${stateFile} 2>/dev/null || echo split)
          case "$mode" in
            split|full) systemctl start "wg-quick-wg-$mode.service" ;;
            *) ;;  # "down" or garbage: leave tunnels off
          esac
        '';
      };

      # Let wheel users start/stop only these two units, no password prompt.
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              (action.lookup("unit") == "wg-quick-wg-split.service" ||
               action.lookup("unit") == "wg-quick-wg-full.service") &&
              subject.isInGroup("wheel")) {
            return polkit.Result.YES;
          }
        });
      '';

      environment.systemPackages = [
        (pkgs.writeShellScriptBin "wg-mode" ''
          set -euo pipefail
          STATE=${stateFile}
          mode="''${1:-}"

          case "$mode" in
            split|full)
              systemctl start "wg-quick-wg-$mode.service"  # Conflicts= stops the other
              echo "$mode" > "$STATE"
              echo "Switched to: $mode (persisted)"
              ;;
            down)
              for u in wg-quick-wg-split.service wg-quick-wg-full.service; do
                systemctl stop "$u"
              done
              echo down > "$STATE"
              echo "Switched to: down (persisted)"
              ;;
            status)
              if systemctl is-active --quiet wg-quick-wg-full.service; then echo full
              elif systemctl is-active --quiet wg-quick-wg-split.service; then echo split
              else echo down
              fi
              ;;
            *)
              echo "Usage: wg-mode {split|full|down|status}"
              echo "Persisted: $(cat "$STATE" 2>/dev/null || echo unknown)"
              exit 1
              ;;
          esac
        '')

        (pkgs.writeShellScriptBin "wg-status" ''
          case "$(wg-mode status)" in
            full)  echo '{"text":" ","class":"full","tooltip":"WireGuard: full (all traffic)"}' ;;
            split) echo '{"text":" ","class":"split","tooltip":"WireGuard: split (10.0.0.0/24)"}' ;;
            *)     echo '{"text":" ","class":"down","tooltip":"WireGuard: down"}' ;;
          esac
        '')

        (pkgs.writeShellScriptBin "wg-menu" ''
          set -euo pipefail
          current=$(wg-mode status)

          declare -A labels=(
            [full]="Change to full"
            [split]="Change to split"
            [down]="Shut down"
          )
          options=()
          for m in full split down; do
            [[ "$m" != "$current" ]] && options+=("''${labels[$m]}")
          done

          chosen=$(printf '%s\n' "''${options[@]}" \
            | ${pkgs.wofi}/bin/wofi --dmenu --prompt "WireGuard: $current") || exit 0

          case "$chosen" in
            "Change to full")  wg-mode full ;;
            "Change to split") wg-mode split ;;
            "Shut down")       wg-mode down ;;
          esac

          pkill -RTMIN+8 waybar 2>/dev/null || true
        '')
      ];
    };
}
