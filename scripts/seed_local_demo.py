"""Seed photo-backed demo listings into a local test API. Never runs on startup."""
import argparse,json,os,urllib.request,urllib.parse,uuid
from pathlib import Path

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--api',required=True)
    parser.add_argument('--email',required=True)
    args=parser.parse_args()
    if urllib.parse.urlparse(args.api).hostname not in ('localhost','127.0.0.1','::1'):
        parser.error('Demo seeding is restricted to a local test API.')
    password=os.environ.get('SHARESPACE_DEMO_PASSWORD')
    if not password: parser.error('Set SHARESPACE_DEMO_PASSWORD for an existing test owner.')
    base=args.api.rstrip('/')
    def request(path,data=None,token=None,method=None,content_type='application/json'):
        headers={'Content-Type':content_type}
        if token:headers['Authorization']='Bearer '+token
        if data is not None and not isinstance(data,bytes):data=json.dumps(data).encode()
        with urllib.request.urlopen(urllib.request.Request(base+path,data=data,headers=headers,method=method),timeout=30) as response:
            return json.load(response) if response.status!=204 else None
    token=request('/api/auth/login',{'email':args.email,'password':password})['token']
    categories={r['slug']:r['id'] for r in request('/api/categories')}
    existing=request('/api/items/mine',token=token)
    demos=[('Demo · Hafta sonu kamp çadırı','kamp-outdoor','tent.jpg',150),('Demo · Fotoğraf makinesi','fotograf-kamera','camera.jpg',250),('Demo · Elektrikli bisiklet','spor-hobi','bicycle.jpg',200)]
    root=Path(__file__).resolve().parents[1]/'demo'/'images'
    for title,category,file,price in demos:
        item=next((r for r in existing if r['title']==title and r['description'].startswith('[DEMO]')),None)
        if item is None:
            item=request('/api/items',{'categoryId':categories[category],'title':title,'description':'[DEMO] Arayüz tanıtımı için örnek ilandır. Fotoğraf temsilidir; gerçek bir kiralama teklifi değildir.','dailyPrice':price,'depositAmount':500,'condition':'İyi','city':'Ankara','district':'Çankaya'},token)
        if not item.get('primaryImageUrl') and not item.get('imageUrls'):
            boundary='sharespace-'+uuid.uuid4().hex
            body=(f'--{boundary}\r\nContent-Disposition: form-data; name="files"; filename="{file}"\r\nContent-Type: image/jpeg\r\n\r\n'.encode()+(root/file).read_bytes()+f'\r\n--{boundary}--\r\n'.encode())
            request(f"/api/items/{item['id']}/images",body,token,content_type=f'multipart/form-data; boundary={boundary}')
        print('Demo ready:',title)
    rows=request('/api/items')
    assert all(any(r['title']==title and r.get('primaryImageUrl') for r in rows) for title,_,_,_ in demos)
    print('Verified: 3 demo listings with API-served photos.')
if __name__=='__main__':main()
