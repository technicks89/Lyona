    // Runs inside an isolated copy of the production shell (#629): the test
    // script sends real keys and asks here what they did.
    IpcHandler {
        target: "interfaceTest"

        function ready(): bool { return root.activePanelWindow !== null; }
        function power(): string {
            return [powerMenuModel.visible, powerMenuModel.confirming,
                powerMenuModel.pendingAction ? powerMenuModel.pendingAction.id : "-"].join(" ");
        }
        function page(): string { return controlCenterModel.visible ? controlCenterModel.page : "closed"; }
        function message(): string { return controlCenterModel.message; }
        function setTheme(name: string): void { controlCenterModel.openAppearance(); controlCenterModel.setTheme(name); }

        function openKeybinds(): void { controlCenterModel.openKeybindsOnScreen(root.activePanelScreen); }
        function utilityVisible(): bool { return controlCenterModel.utilityVisible; }
        function keybinds(): string { return utilityUnderTest.rowsForPage().map(row => row.keys).join(","); }

        function category(): string { return systemHealthModel.selectedCategory; }
        function healthConfirming(): bool { return systemHealthModel.confirming; }
        function healthBusy(): bool { return systemHealthModel.busy; }
        function healthMessage(): string { return systemHealthModel.repairMessage; }
        function healthRow(): string {
            const row = systemHealthModel.rows.find(item => item.id === "broken-unit");
            return row ? row.status + " " + row.summary : "none";
        }
        function healthUserRows(): string {
            return systemHealthModel.rows.map(row => row.id).filter(id => id.startsWith("user-")).sort().join(" ");
        }
        function askRepair(): void {
            systemHealthModel.requestRepair({ kind: "check", category: "services", status: "error", id: "broken-unit",
                title: "Broken", summary: "Failed", evidence: "", repairId: "restart-bluetooth",
                repairLabel: "Restart Bluetooth", privilege: "system" });
        }

        function wifiCount(): int { return networkModel.wifiNetworks.length; }
        function wifi(ssid: string): void {
            networkModel.connectWifi(networkModel.wifiNetworks.find(row => row.ssid === ssid), "panel");
        }
        function wifiPassword(text: string): void {
            networkModel.wifiPassword = text;
            networkModel.connectSelectedWifi("panel");
        }
        // Closed before the helper has read the password.
        function wifiPasswordAndClose(text: string): void {
            wifiPassword(text);
            networkModel.close();
        }
        function wifiState(): string {
            return [networkModel.busy ? "busy" : "idle", networkModel.wifiPasswordPromptVisible
                ? "asks for " + networkModel.wifiPromptNetwork.ssid + ": " + networkModel.wifiPromptMessage : "no prompt",
                networkModel.message].join(" | ");
        }
        function joinHidden(ssid: string): void {
            networkModel.openHiddenPrompt();
            networkModel.hiddenSsid = ssid;
            networkModel.hiddenSecurity = "open";
            networkModel.joinHidden();
        }
        function hiddenState(): string {
            return [networkModel.busy ? "busy" : "idle", networkModel.hiddenPromptVisible ? "open" : "closed",
                networkModel.hiddenSsid, networkModel.hiddenMessage].join(" | ");
        }
        function typeWifiPassword(text: string): void { networkModel.wifiPassword = text; }
        function openSettings(section: string): void {
            settingsModel.openOnScreen(root.activePanelScreen);
            settingsModel.selectSection(section);
        }
        function wifiIn(ssid: string, origin: string): void {
            networkModel.connectWifi(networkModel.wifiNetworks.find(row => row.ssid === ssid), origin);
        }
        function wifiReread(): void { networkModel.refresh(false); }
        function wifiReading(): bool { return networkModel.initialLoading; }

        // What has the keyboard in a window: its row's name, or its own label.
        function contentOf(window: string): var {
            return { "network": popupNetwork, "bluetooth": popupBluetooth, "audio": popupControls,
                "settings": settingsWindow }[window].contentItem;
        }
        function focusIn(window: string): var { return contentOf(window).Window.activeFocusItem; }
        // Shown, and what is in it has the keyboard.
        function hasKeyboard(window: string): bool {
            const content = contentOf(window);
            return content.Window.active && focusIn(window) !== null && focusIn(window) !== content;
        }
        function focused(window: string): string {
            const item = focusIn(window);
            for (let above = item; above; above = above.parent)
                if (above.modelData) return above.modelData.ssid || above.modelData.name;
            return item && item.label ? item.label : "";
        }
        function focusedLabel(window: string): string {
            const item = focusIn(window);
            return item && item.visible && item.label ? item.label : "";
        }
        // The password field is shown and is what the keys go to.
        function passwordHasKeyboard(): bool {
            const item = focusIn("settings");
            return hasKeyboard("settings") && item.visible && item.echoMode === TextInput.Password;
        }
        function focusedDevice(): string {
            for (let above = focusIn("settings"); above; above = above.parent)
                if (above.modelData) return above.modelData.device || "";
            return "";
        }
        function bluetoothReread(): void { bluetoothModel.refresh(false, "settings"); }
        function bluetoothReading(): bool { return bluetoothModel.initialLoading; }
        function focusInView(window: string): bool {
            const item = focusIn(window);
            let list = item.parent;
            while (list && typeof list.itemAtIndex !== "function") list = list.parent;
            const top = item.mapToItem(list, 0, 0).y;
            return top >= 0 && top + item.height <= list.height;
        }
        function settingsVisible(): bool { return settingsModel.visible; }
        function settingsSearch(): string { return "[" + settingsModel.searchQuery + "]"; }
        function wifiTyped(): string { return "[" + networkModel.wifiPassword + "]"; }
        function selectedWifi(): string {
            const network = networkModel.selectedWifiNetwork();
            return network ? network.ssid : "none";
        }
        function networkVisible(): bool { return networkModel.visible; }
        function bluetoothVisible(): bool { return bluetoothModel.visible; }
        function audioVisible(): bool { return controlsModel.visible; }
        function audioBusy(): bool { return controlsModel.busy; }
        function openAudio(): void { controlsModel.open(); }
        function audio(): string {
            return controlsModel.volumePercent + " " + controlsModel.outputDevices.map(device => device.name).join(",");
        }
        // Refused, as a saved profile bound to the adapter: which one is asked for.
        function refusedOn(device: string): string {
            const networks = networkModel.wifiNetworks;
            // Its own row: the prompt, opened and cancelled at once, can close the
            // popup, and what is read then has no Wi-Fi list.
            const known = { "row": "known", "active": false, "bssid": "AA:AA:AA:AA:AA:01", "ssid": "Known", "signal": "80",
                "security": "WPA2", "channel": "1", "device": "wlan0", "secured": true };
            networkModel.wifiNetworks = [known, Object.assign({}, known, { "device": "wlan1" })];
            networkModel.visible = true;
            networkModel.actionOrigin = "panel";
            networkModel.finishAction(21, "wrong password", "network\t" + device + "\twpa-psk\tKnown\n");
            const asked = networkModel.wifiPromptNetwork ? networkModel.wifiPromptNetwork.device : "none";
            networkModel.cancelWifiPasswordPrompt();
            networkModel.wifiNetworks = networks;
            return asked;
        }
        function wifiStatus(): string { return networkModel.linkState + " " + networkModel.statusText; }
        function wifiScan(): string { networkModel.refresh(true); return String(networkModel.scanning); }
        function wifiScanning(): bool { return networkModel.scanning; }

        function closeBluetooth(): void { bluetoothModel.close(); }
        function cancelAndClose(): void {
            bluetoothModel.cancelPairing();
            bluetoothModel.close();
        }
        function openBluetooth(): void { bluetoothModel.open(); }
        function pair(): void { bluetoothModel.action("bluetooth-pair", ["AA:BB:CC:DD:EE:02"], "panel"); }
        function bluetooth(): string {
            return [bluetoothModel.busy ? "busy" : "idle", bluetoothModel.statusText, bluetoothModel.message].join(" | ");
        }
    }
