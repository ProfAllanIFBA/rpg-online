// Vistas estáticas opcionais. Desenho local em baixa resolução, sem downloads.
export function perspectiva(fundo) {
    const tela = document.createElement('canvas');
    tela.width = 480;
    tela.height = 216;
    tela.setAttribute('role', 'img');
    tela.setAttribute('aria-label', { arco: 'Arco entre tochas', galeria: 'Galeria com baú', cripta: 'Cripta iluminada' }[fundo]);
    const ctx = tela.getContext('2d');
    const azul = fundo === 'cripta';
    const galeria = fundo === 'galeria';
    const escuro = '#0c1020';
    const pedra = ['#232939','#303446','#41445a','#54566a','#656779'];
    const bloco = (x,y,w,h,cor) => { ctx.fillStyle = cor; ctx.fillRect(x,y,w,h); };
    const luz = (x,y,r,cor) => {
        const g = ctx.createRadialGradient(x,y,0,x,y,r);
        g.addColorStop(0,cor);
        g.addColorStop(1,'transparent');
        ctx.save();
        ctx.globalCompositeOperation = 'lighter';
        bloco(x-r,y-r,2*r,2*r,g);
        ctx.restore();
    };
    bloco(0,0,480,216,escuro);
    // Placas de piso e teto projetadas em direção ao ponto de fuga.
    for (let i=1; i<=13; i++) {
        const y = 1400 / i;
        const proximo = 1400 / (i+1);
        for (let j=-10; j<10; j++) {
            ctx.fillStyle = pedra[(i+j+10)%3];
            ctx.strokeStyle = '#131623';
            ctx.beginPath();
            for (const [coluna,h] of [[j,y],[j+1,y],[j+1,proximo],[j,proximo]]) {
                ctx.lineTo(240+coluna*h*.88,100+h*.29);
            }
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
        }
    }
    function arco(escala, nivel) {
        ctx.save();
        ctx.translate(240,105);
        ctx.scale(escala,escala);
        for (let lado of [-1,1]) {
            ctx.save();
            ctx.scale(lado,1);
            for (let y=-144; y<32; y+=16) {
                for (let x=56; x<184; x+=32) {
                    tijolo(x,y,31,15,nivel+((x+y/2)%3===0 ? 1 : 0));
                }
            }
            for (let i=0;i<5;i++) tijolo(42,i*14-28,22,13,nivel+1);
            tijolo(38,-32,30,7,nivel+2);
            tijolo(38,36,30,7,nivel+1);
            ctx.restore();
        }
        for (let i=0;i<15;i++) {
            ctx.save();
            ctx.translate(0,-24);
            ctx.rotate((i-7)*Math.PI/15);
            ctx.fillStyle = i===7 && !azul ? '#a47947' : pedra[nivel+(i%2)];
            ctx.beginPath();
            ctx.moveTo(-4,-42); ctx.lineTo(-6,-63); ctx.lineTo(6,-63); ctx.lineTo(4,-42);
            ctx.fill();
            bloco(-4,-43,8,2,pedra[nivel+2]);
            ctx.restore();
        }
        ctx.restore();
    }
    function tijolo(x,y,w,h,n) {
        bloco(x,y,w,h,pedra[n]);
        bloco(x,y,w,1,pedra[Math.min(n+1,4)]);
        bloco(x,y+h-2,w,2,'#11132485');
    }
    for (const escala of [0.42,0.68,1,1.53,2.45,3.95]) {
        arco(escala,escala<1 ? 0 : escala<2 ? 2 : 1);
    }
    luz(240,100,112,azul ? '#1d9bfd' : '#26566c');
    for (const x of [108,372]) {
        bloco(x-2,82,5,32,'#25191a');
        bloco(x-6,81,13,7,'#685038');
        bloco(x-7,81,15,2,'#eeb15f');
        luz(x,76,105,azul ? '#07579c' : '#bd4612');
        luz(x,76,42,azul ? '#3ba4ed' : '#ff8b22');
        for (let i=0; i<22; i++) {
            const w = Math.round((22-i)/4);
            bloco(x-w+Math.round(Math.sin(i*.4)*2),80-i,w*2+1,1,i<10 ? '#fff8be' : azul ? '#99ffff' : '#ffb949');
        }
    }
    if (galeria || azul) {
        ctx.save();
        ctx.translate(azul ? 240 : 326,azul ? 136 : 155);
        ctx.fillStyle = '#0708119c';
        ctx.beginPath(); ctx.ellipse(0,18,50,8,0,0,Math.PI*2); ctx.fill();
        if (azul) {
            tijolo(-35,-6,70,22,1); tijolo(-40,-12,80,8,3);
            for (let y=0;y<125;y++) tijolo(-18+y*.23,y-124,24,1,'#66dfff32');
            luz(0,-15,55,'#28a4b5');
        } else {
            bloco(-32,-17,64,37,'#1b1120');
            for (let i=0;i<5;i++) bloco(-30,-15+i*7,60,6,i<2 ? '#ac582a' : '#713421');
            for (const x of [-26,21]) bloco(x,-16,5,35,'#d59847');
            bloco(-30,-4,60,4,'#f1b558'); bloco(-5,-5,10,12,'#ffd57b'); bloco(-1,-2,3,6,'#341923');
        }
        ctx.restore();
    }
    const sombra = ctx.createRadialGradient(240,100,72,240,100,252);
    sombra.addColorStop(0,'#04071300'); sombra.addColorStop(1,'#040713cf');
    bloco(0,0,480,216,sombra);
    return tela;
}
