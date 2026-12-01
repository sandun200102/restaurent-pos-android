const intervals={every:0,'5':300000,'10':600000,'15':900000,'30':1800000,'60':3600000,daily:86400000};
function validInterval(v){return typeof v==='string'&&Object.hasOwn(intervals,v)}
function due({interval,lastCloud,revision,uploadedRevision,now=Date.now()}){if(!validInterval(interval))interval='daily';if(interval==='every')return revision!==uploadedRevision||!lastCloud;return !lastCloud||now-Date.parse(lastCloud)>=intervals[interval]||!Number.isFinite(Date.parse(lastCloud));}
module.exports={validInterval,due};
