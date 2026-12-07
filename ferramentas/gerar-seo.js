// Rode "node ferramentas/gerar-seo.js" sempre que mudar variedades.js.
// Gera uma página por variedade, a lista fixa do catálogo e o sitemap.xml.
const fs=require("fs"),path=require("path"),R=path.join(__dirname,"..");
const rd=f=>fs.readFileSync(path.join(R,f),"utf8"),wr=(f,t)=>fs.writeFileSync(path.join(R,f),t);
const VAR=new Function(rd("variedades.js")+";return VAR")();
const BASE="https://brasplantmudas.com.br/",hoje=new Date().toISOString().slice(0,10);
const esc=t=>String(t).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;");
const slug=n=>n.toLowerCase().replace(/[^a-z0-9]+/g,"-").replace(/^-|-$/g,"");
const GN={r:"RIDESA (RB)",i:"IAC",c:"CTC"},inst=n=>/^RB/.test(n)?"r":/^IAC/.test(n)?"i":"c";
const AL={f:"favorável (A/B)",m:"intermediário (C)",r:"restritivo (D/E)"},EL={i:"início",m:"meio",f:"fim"};
const cat=rd("catalogo.html");
const style=cat.match(/<style>[\s\S]*?<\/style>/)[0],header=cat.match(/<header>[\s\S]*?<\/header>/)[0].replace(/href="index\.html"/g,'href="../"');
fs.rmSync(path.join(R,"variedades"),{recursive:true,force:true});fs.mkdirSync(path.join(R,"variedades"));
for(const x of VAR){
 const u=BASE+"variedades/"+slug(x.n)+".html",g=/^Tecna/i.test(x.n)?"Tecna":GN[inst(x.n)];
 const titulo=`Muda de cana ${x.n}: características | Brasplant`;
 const desc=[`Variedade de cana ${x.n} (${g})`,x.m.toLowerCase(),(x.d||[]).slice(0,3).join(", ").toLowerCase()].filter(Boolean).join(": ").slice(0,130)+". Peça cotação de mudas.";
 const ld={"@context":"https://schema.org","@type":"BreadcrumbList",itemListElement:[["Início",BASE],["Catálogo de variedades",BASE+"catalogo.html"],[x.n,u]].map((v,i)=>({"@type":"ListItem",position:i+1,name:v[0],item:v[1]}))};
 const wa="https://wa.me/5519999467080?text="+encodeURIComponent("Olá! Tenho interesse nas mudas da variedade "+x.n+".");
 const li=[x.a.length&&`<p><b>Ambiente de produção:</b> ${x.a.map(k=>AL[k]).join(", ")}</p>`,x.e.length&&`<p><b>Época de colheita:</b> ${x.e.map(k=>EL[k]).join(", ")} de safra</p>`].filter(Boolean).join("");
 wr("variedades/"+slug(x.n)+".html",`<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(titulo)}</title>
<meta name="description" content="${esc(desc)}">
<link rel="canonical" href="${u}">
<meta property="og:title" content="${esc(titulo)}"><meta property="og:url" content="${u}"><meta property="og:image" content="${BASE}img/og.jpg">
<link rel="icon" href="../favicon.svg" type="image/svg+xml">
<script type="application/ld+json">${JSON.stringify(ld)}</script>
${style}
</head><body>
${header}
<main><div class="w" style="padding-top:28px;padding-bottom:48px">
<p><a href="../">Início</a> › <a href="../catalogo.html">Catálogo</a> › ${esc(x.n)}</p>
<h1>Cana-de-açúcar ${esc(x.n)}</h1>
<p>${esc(g)}${x.m?" · "+esc(x.m):""}</p>
${li}
${x.d&&x.d.length?`<h2>Pontos fortes</h2><ul>${x.d.map(c=>`<li>${esc(c)}</li>`).join("")}</ul>`:""}
<h2>Observações</h2><p>${esc(x.o)}</p>
<h2>Mudas e plantio</h2><p>A Brasplant Mudas, em Mogi Mirim – SP, produz mudas de cana-de-açúcar e faz o plantio mecanizado para usinas e fornecedores. Confirme a disponibilidade e a indicação para a sua área com a nossa equipe.</p>
<p><a class="btn" href="${wa}" target="_blank" rel="noopener">Cotar ${esc(x.n)}</a></p>
<p><a href="../catalogo.html">Ver todas as variedades</a></p>
</div></main></body></html>
`);
}
const lista=VAR.map(x=>`<li><div><b><a href="variedades/${slug(x.n)}.html">${esc(x.n)}</a></b><br><span>${esc((x.m?x.m+" · ":"")+x.o)}</span></div></li>`).join("");
wr("catalogo.html",cat.replace(/<ul class="vars" id="vars">[\s\S]*?<\/ul>/,()=>`<ul class="vars" id="vars">${lista}</ul>`));
const urls=["","catalogo.html",...VAR.map(x=>"variedades/"+slug(x.n)+".html")];
wr("sitemap.xml",`<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls.map(u=>`  <url><loc>${BASE}${u}</loc><lastmod>${hoje}</lastmod></url>`).join("\n")}
</urlset>
`);
console.log(VAR.length,"variedades");
