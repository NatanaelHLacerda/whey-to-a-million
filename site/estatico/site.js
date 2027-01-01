(function () {
  "use strict";
  var $ = function (s) { return document.querySelector(s); };

  // o botão do sistema de quem está vendo vem primeiro
  var linux = /Linux|X11/.test(navigator.userAgent) && !/Android/.test(navigator.userAgent);
  document.querySelectorAll(".baixe").forEach(function (b) {
    if (!linux) return;
    var l = b.querySelector("[data-sistema=linux]"), w = b.querySelector("[data-sistema=windows]");
    if (!l || !w) return;      // na capa, os botões são de comprar
    b.insertBefore(l, w); l.classList.remove("claro"); w.classList.add("claro");
  });

  var cpf = $("#cpf");
  if (cpf) cpf.addEventListener("input", function () {
    var n = cpf.value.replace(/\D/g, "").slice(0, 11);
    cpf.value = n.replace(/^(\d{3})(\d)/, "$1.$2").replace(/^(\d{3}\.\d{3})(\d)/, "$1.$2").replace(/^(\d{3}\.\d{3}\.\d{3})(\d)/, "$1-$2");
  });

  // um clique só, para não criar dois pedidos
  document.querySelectorAll("form").forEach(function (x) {
    x.addEventListener("submit", function () { var b = x.querySelector("button"); setTimeout(function () { b.disabled = true; b.setAttribute("aria-busy", "true"); }); });
  });
  addEventListener("pageshow", function () { document.querySelectorAll("form button").forEach(function (b) { b.disabled = false; b.removeAttribute("aria-busy"); }); });

  document.querySelectorAll("[data-copia]").forEach(function (b) {
    b.addEventListener("click", function () {
      var t = document.getElementById(b.dataset.copia); t.select();
      var fim = function () { b.textContent = "Copiado"; setTimeout(function () { b.textContent = "Copiar"; }, 2500); };
      if (navigator.clipboard) navigator.clipboard.writeText(t.value).then(fim); else { document.execCommand("copy"); fim(); }
    });
  });

  // espera o Pix cair
  var espera = $("#espera"), vezes = 0;
  function ver() {
    fetch("/api/pedido").then(function (r) { return r.json(); }).then(function (d) {
      if (d.estado !== "aberto") { location.href = "/baixar"; return; }
      depois();
    }).catch(depois);
  }
  function depois() {
    if (++vezes > 400) { espera.textContent = "Ainda não vi o pagamento. Se você já pagou, atualize a página."; return; }
    setTimeout(ver, vezes < 100 ? 4000 : 10000);
  }
  if (espera) depois();
})();
