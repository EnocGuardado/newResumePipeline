  // Assembled at runtime so the address isn't sitting in the page source for scrapers.
  (function () {
    var a = ["enocisworking", "gmail.com"].join("@");
    var el = document.getElementById("email");
    el.href = "mailto:" + a;
    el.textContent = "Email";
    document.getElementById("year").textContent = new Date().getFullYear();
  })();
