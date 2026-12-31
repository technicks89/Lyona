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
        function wifiState(): string {
            return [networkModel.busy ? "busy" : "idle", networkModel.wifiPasswordPromptVisible
                ? "asks for " + networkModel.wifiPromptNetwork.ssid + ": " + networkModel.wifiPromptMessage : "no prompt",
                networkModel.message].join(" | ");
        }
        function wifiStatus(): string { return networkModel.linkState + " " + networkModel.statusText; }
        function wifiScan(): string { networkModel.refresh(true); return String(networkModel.scanning); }
        function wifiScanning(): bool { return networkModel.scanning; }

        function openBluetooth(): void { bluetoothModel.open(); }
        function pair(): void { bluetoothModel.action("bluetooth-pair", ["AA:BB:CC:DD:EE:02"], "panel"); }
        function bluetooth(): string {
            return [bluetoothModel.busy ? "busy" : "idle", bluetoothModel.statusText, bluetoothModel.message].join(" | ");
        }
    }
