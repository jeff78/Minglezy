// Ouvre la politique dans la langue du navigateur. Sans JavaScript, la liste des langues reste affichée.
(function () {
  var pages = ["en", "en-gb", "fr", "de", "es", "es-419", "it", "pt-br", "pt-pt", "ru", "ja", "ko", "hi", "zh-hans", "zh-hant"];
  var latam = ["419", "MX", "AR", "CO", "CL", "PE", "VE", "EC", "GT", "CU", "BO", "DO", "HN", "PY", "SV", "NI", "CR", "PA", "UY", "PR"];
  var british = ["GB", "IE", "AU", "NZ", "ZA", "IN"];
  function pick(tag) {
    var parts = String(tag).replace("_", "-").split("-");
    var lang = parts[0].toLowerCase();
    var rest = parts.slice(1).map(function (p) { return p.toUpperCase(); });
    var region = rest.filter(function (p) { return p.length === 2 || /^\d{3}$/.test(p); })[0] || "";
    if (lang === "zh") {
      var traditional = rest.indexOf("HANT") !== -1 || ["TW", "HK", "MO"].indexOf(region) !== -1;
      return traditional ? "zh-hant" : "zh-hans";
    }
    if (lang === "pt") return region === "PT" ? "pt-pt" : "pt-br";
    if (lang === "es") return latam.indexOf(region) !== -1 ? "es-419" : "es";
    if (lang === "en") return british.indexOf(region) !== -1 ? "en-gb" : "en";
    return pages.indexOf(lang) !== -1 ? lang : null;
  }
  if (location.search.indexOf("langues") !== -1) return;
  var wanted = (navigator.languages && navigator.languages.length) ? navigator.languages : [navigator.language || "en"];
  for (var i = 0; i < wanted.length; i++) {
    var folder = pick(wanted[i]);
    if (folder) { location.replace(folder + "/"); return; }
  }
  location.replace("en/");
})();
