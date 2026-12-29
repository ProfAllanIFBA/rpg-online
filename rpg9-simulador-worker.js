import {duelo} from './rpg9-simulador-motor.js?v=1';
self.onmessage=({data})=>{
    try{self.postMessage(duelo(data.x,data.perfis,data.config));}
    catch(e){self.postMessage({erro:e.message});}
};
