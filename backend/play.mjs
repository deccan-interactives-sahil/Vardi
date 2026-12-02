// NEW: Android Publisher credentials belong on the operator's server.
import { createSign } from 'node:crypto';
import { readFile } from 'node:fs/promises';

const scope='https://www.googleapis.com/auth/androidpublisher';
function jwtPart(value) { return Buffer.from(JSON.stringify(value)).toString('base64url'); }

export function createPlayVerifier(credentialPath) {
  let flight, expires=0;
  async function token() {
    if(!credentialPath)throw Object.assign(new Error('Play verification is unavailable'),{status:503});
    if(flight&&Date.now()<expires)return flight;
    expires=Date.now()+30000;
    flight=(async()=>{
      const credentials=JSON.parse(await readFile(credentialPath,'utf8'));
      const now=Math.floor(Date.now()/1000);
      const claim=jwtPart({alg:'RS256',typ:'JWT'})+'.'+jwtPart({iss:credentials.client_email,scope,
        aud:'https://oauth2.googleapis.com/token',iat:now,exp:now+3600});
      const signed=createSign('RSA-SHA256').update(claim).sign(credentials.private_key,'base64url');
      const res=await fetch('https://oauth2.googleapis.com/token',{
        method:'POST',signal:AbortSignal.timeout(8000),
        body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:claim+'.'+signed})
      });
      if(!res.ok)throw new Error('Publisher authentication failed');
      const body=await res.json();
      if(typeof body.access_token!=='string')throw new Error('Publisher token is missing');
      expires=Date.now()+Math.max(60,Math.min(3500,body.expires_in-60))*1000;
      return body.access_token;
    })().catch(error=>{flight=null;expires=0;throw error;});
    return flight;
  }

  const verify = async (product, purchaseToken) => {
    const path='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.vardi.fitness/purchases/products/';
    const result=await fetch(path+encodeURIComponent(product)+'/tokens/'+encodeURIComponent(purchaseToken),{
      headers:{Authorization:'Bearer '+await token()},signal:AbortSignal.timeout(8000)
    });
    if(result.status===404||result.status===410)return false;
    if(!result.ok)throw Object.assign(new Error('Publisher verification unavailable'),{status:502});
    const purchase=await result.json();
    return purchase.purchaseState===0 && purchase.consumptionState===0 &&
      (!purchase.productId || purchase.productId===product);
  };
  let readiness, readyUntil = 0;
  verify.ready = async () => {
    if (readiness && Date.now() < readyUntil) return readiness;
    readyUntil = Date.now() + 30_000;
    readiness = (async () => {
      try {
        const result = await fetch(
          'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.vardi.fitness/oneTimeProducts?pageSize=1',
          {headers:{Authorization:'Bearer '+await token()},signal:AbortSignal.timeout(5000)},
        );
        if (!result.ok) return false;
        const products = (await result.json()).oneTimeProducts;
        return Array.isArray(products) && products.length > 0;
      } catch {
        return false;
      }
    })();
    return readiness;
  };
  return verify;
}
