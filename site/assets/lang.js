// Referme le sélecteur de langue en touchant ailleurs ou avec Échap. Sans JavaScript, il reste utilisable.
(function () {
  var menu = document.querySelector("details.lang");
  if (!menu) return;
  document.addEventListener("click", function (event) {
    if (menu.open && !menu.contains(event.target)) menu.open = false;
  });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && menu.open) {
      menu.open = false;
      menu.querySelector("summary").focus();
    }
  });
  menu.addEventListener("toggle", function () {
    var current = menu.querySelector('[aria-current="page"]');
    if (menu.open && current && current.scrollIntoView) current.scrollIntoView({ block: "nearest" });
  });
})();
