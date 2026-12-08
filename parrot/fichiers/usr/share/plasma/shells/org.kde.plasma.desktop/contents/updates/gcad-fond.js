// GCAD OS Fantôme : fond d'écran G-CAD sur chaque bureau (une fois par utilisateur)
var bureaux = desktops();
for (var i = 0; i < bureaux.length; i++) {
    var d = bureaux[i];
    d.wallpaperPlugin = "org.kde.image";
    d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    d.writeConfig("Image", "file:///usr/share/backgrounds/gcad/gcad-fond.jpg");
    d.writeConfig("FillMode", "2");
}
