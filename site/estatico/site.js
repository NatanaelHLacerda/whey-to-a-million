(function () {
  "use strict";
  var $ = function (s) { return document.querySelector(s); };

  // o botão do sistema de quem está vendo vem primeiro
  var linux = /Linux|X11/.test(navigator.userAgent) && !/Android/.test(navigator.userAgent);
  document.querySelectorAll(".baixe").forEach(function (b) {
    if (!linux) return;
    var l = b.querySelector("[data-sistema=linux]"), w = b.querySelector("[data-sistema=windows]");
    b.insertBefore(l, w); l.classList.remove("claro"); w.classList.add("claro");
  });

  // fazendas abertas agora
  var f = $("#fazendas");
  if (f) fetch("/api/fazendas").then(function (r) { return r.json(); }).then(function (lista) {
    f.textContent = "";
    if (!lista.length) { var p = document.createElement("p"); p.textContent = f.dataset.vazio; f.append(p); return; }
    var ul = document.createElement("ul");
    lista.forEach(function (x) {
      var li = document.createElement("li"), b = document.createElement("b"), s = document.createElement("span");
      if (x.vip) li.className = "ouro";
      b.textContent = "Fazenda de " + x.nome;
      s.textContent = "Faturou $ " + x.fat.toLocaleString("pt-BR") + (x.gente ? ". " + x.gente + (x.gente > 1 ? " pessoas lá agora" : " pessoa lá agora") : "");
      li.append(b, s); ul.append(li);
    });
    f.append(ul);
  }).catch(function () { f.textContent = "Não consegui ver as fazendas agora."; });

  // quem veio pelo jogo traz o código depois do #, que não vai para o servidor nem fica no histórico
  var c = $("#codigo");
  if (/^#[A-Z0-9]{8}$/.test(location.hash)) {
    var veio = location.hash.slice(1);
    history.replaceState(null, "", location.pathname);
    if (c) { c.value = veio; c.form.submit(); }
  }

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

  var copiar = $("#copiar");
  if (copiar) copiar.addEventListener("click", function () {
    var t = $("#copia"); t.select();
    var fim = function () { copiar.textContent = "Código copiado"; setTimeout(function () { copiar.textContent = "Copiar código"; }, 2500); };
    if (navigator.clipboard) navigator.clipboard.writeText(t.value).then(fim); else { document.execCommand("copy"); fim(); }
  });

  // espera o Pix cair
  var espera = $("#espera"), vezes = 0;
  function ver() {
    fetch("/api/pedido").then(function (r) { return r.json(); }).then(function (d) {
      if (d.estado !== "aberto") { location.href = "/vip"; return; }
      depois();
    }).catch(depois);
  }
  function depois() {
    if (++vezes > 400) { espera.textContent = "Ainda não vi o pagamento. Se você já pagou, atualize a página."; return; }
    setTimeout(ver, vezes < 100 ? 4000 : 10000);
  }
  if (espera) depois();
})();
