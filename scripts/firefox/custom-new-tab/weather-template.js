(() => {
  'use strict';
  /*__LOCAL_WEATHER_CONFIG__*/
  const weather=document.getElementById('weather');
  let controller=null, revision=0;
  async function update({visible,mode,city}) {
    const seq=++revision;if(controller)controller.abort();controller=null;
    weather.hidden=!visible;if(!visible)return;
    const location=mode==='manual'?String(city||'').trim():mode==='automatic'?'auto:ip':LOCATION;
    if(!location){weather.textContent='Choose a city in settings';return;}
    weather.textContent='Loading weather…';controller=new AbortController();
    try {
      const url=new URL('https://api.weatherapi.com/v1/current.json');url.searchParams.set('key',API_KEY);url.searchParams.set('q',location);url.searchParams.set('aqi','yes');
      const response=await fetch(url.href,{signal:controller.signal,credentials:'omit'});if(!response.ok)throw new Error('weather response');
      const data=await response.json();if(seq!==revision)return;
      if(typeof data?.location?.name!=='string'||typeof data?.current?.condition?.text!=='string'||!Number.isFinite(data?.current?.temp_c)||!Number.isFinite(data?.current?.feelslike_c))throw new Error('weather data');
      const title=document.createElement('div');title.textContent=`${data.location.name}: ${Math.round(data.current.temp_c)}°C, ${data.current.condition.text}`;
      const feels=document.createElement('div');feels.textContent=`Feels like: ${Math.round(data.current.feelslike_c)}°C`;feels.style.fontSize='.85rem';feels.style.color='var(--muted)';weather.replaceChildren(title,feels);
    } catch(_) {if(seq===revision)weather.textContent='Weather unavailable';}
  }
  document.addEventListener('custom-new-tab-weather',event=>{const detail=event.detail;if(detail&&typeof detail.visible==='boolean')update(detail);});
})();
