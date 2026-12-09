// Palettes.qml - the colour schemes of the bar, panels, popups, Settings and notifications (chosen in Settings > Appearance).
// bg = background, fg = text, muted = borders and off things, dim = secondary text, bright = headings, icon = the accent
// (all icons and highlights; Settings > Appearance can replace it with any colour).
import QtQuick

QtObject {
    readonly property var order: ["tokyo-night", "catppuccin", "nord", "gruvbox", "dracula", "rose-pine", "everforest"]
    readonly property var presets: ({
        "tokyo-night": { name: "Tokyo Night", bg: "#1a1b26", fg: "#a9b1d6", muted: "#444b6a", bright: "#c0caf5", purple: "#ad8ee6",
                         red: "#f7768e", yellow: "#e0af68", blue: "#7aa2f7", dim: "#787c99", icon: "#0db9d7" },
        "catppuccin":  { name: "Catppuccin Mocha", bg: "#1e1e2e", fg: "#bac2de", muted: "#45475a", bright: "#cdd6f4", purple: "#cba6f7",
                         red: "#f38ba8", yellow: "#f9e2af", blue: "#89b4fa", dim: "#7f849c", icon: "#94e2d5" },
        "nord":        { name: "Nord", bg: "#2e3440", fg: "#d8dee9", muted: "#4c566a", bright: "#eceff4", purple: "#b48ead",
                         red: "#bf616a", yellow: "#ebcb8b", blue: "#81a1c1", dim: "#8d98ad", icon: "#88c0d0" },
        "gruvbox":     { name: "Gruvbox", bg: "#282828", fg: "#ebdbb2", muted: "#504945", bright: "#fbf1c7", purple: "#d3869b",
                         red: "#fb4934", yellow: "#fabd2f", blue: "#83a598", dim: "#a89984", icon: "#8ec07c" },
        "dracula":     { name: "Dracula", bg: "#282a36", fg: "#f8f8f2", muted: "#44475a", bright: "#ffffff", purple: "#bd93f9",
                         red: "#ff5555", yellow: "#f1fa8c", blue: "#82aaff", dim: "#a0a6bf", icon: "#8be9fd" },
        "rose-pine":   { name: "Rose Pine", bg: "#191724", fg: "#e0def4", muted: "#403d52", bright: "#f4f0ff", purple: "#c4a7e7",
                         red: "#eb6f92", yellow: "#f6c177", blue: "#7aa2c7", dim: "#908caa", icon: "#9ccfd8" },
        "everforest":  { name: "Everforest", bg: "#2d353b", fg: "#d3c6aa", muted: "#475258", bright: "#e6dec1", purple: "#d699b6",
                         red: "#e67e80", yellow: "#dbbc7f", blue: "#7fbbb3", dim: "#859289", icon: "#83c092" }
    })
}
