#!/usr/bin/env bash
# Called only with generated hex credentials on stdin. Pipe output to podman secret.
set -euo pipefail
read -r web
read -r rdp
[[ $web =~ ^[a-f0-9]{40}$ && $rdp =~ ^[a-f0-9]{40}$ ]]
cat <<XML
<user-mapping>
  <authorize username="omarchy" password="$web">
    <connection name="Omarchy">
      <protocol>rdp</protocol>
      <param name="hostname">127.0.0.1</param>
      <param name="port">${1:-3389}</param>
      <param name="username">omarchy</param>
      <param name="password">$rdp</param>
      <param name="security">nla</param>
      <param name="ignore-cert">true</param>
      <param name="disable-audio">true</param>
      <param name="width">1280</param>
      <param name="height">720</param>
    </connection>
  </authorize>
</user-mapping>
XML
