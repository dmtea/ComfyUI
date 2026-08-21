#!/bin/bash
# Синк: workflows/ (API-оригиналы, рабочие для /prompt) -> UI-библиотека ComfyUI (конверт api2ui)
# Правило DM: любая правка workflow -> запуск этого скрипта -> UI обновлён сам.
set -e
WDIR=/home/dm/Projects/orchestra-backends/comfyui/workflows
UIDIR=/mnt/data/comfyui-user/default/workflows

python3 - "$WDIR" "$UIDIR" <<'EOF'
import json, sys, os, hashlib

wdir, uidir = sys.argv[1], sys.argv[2]

def api2ui(api):
    W = {"CheckpointLoaderSimple": lambda i:[i["ckpt_name"]],
         "CLIPLoader": lambda i:[i["clip_name"], i.get("type","")],
         "VAELoader": lambda i:[i["vae_name"]],
         "CLIPTextEncode": lambda i:[i["text"]],
         "KSampler": lambda i:[i["seed"],"fixed",i["steps"],i["cfg"],i["sampler_name"],i["scheduler"],i["denoise"]],
         "LoadImage": lambda i:[i["image"],"image"],
         "ImageScaleToTotalPixels": lambda i:[i["upscale_method"], i["megapixels"]],
         "CLIPLoaderEncodeQwenImageEdit": lambda i:[i["prompt_text"]],
         "VAEEncode": lambda i:[], "VAEDecode": lambda i:[],
         "SaveImage": lambda i:[i["filename_prefix"]],
         "ControlNetLoader": lambda i:[i["control_net_name"]],
         "ControlNetApplyAdvanced": lambda i:[i["strength"],i["start_percent"],i["end_percent"]],
         "IPAdapterUnifiedLoader": lambda i:[i["preset"]],
         "IPAdapter": lambda i:[i["weight"],i.get("weight_faceidv2",False),i["weight_type"],i["combine_embeds"],i["start_at"],i["end_at"],i["embeds_scaling"]],
         "EmptyLatentImage": lambda i:[i["width"],i["height"],i["batch_size"]]}
    O = {"CheckpointLoaderSimple":["MODEL","CLIP","VAE"],"CLIPLoader":["CLIP"],"VAELoader":["VAE"],
         "CLIPTextEncode":["CONDITION"],"KSampler":["LATENT"],"LoadImage":["IMAGE","MASK"],
         "ImageScaleToTotalPixels":["IMAGE"],"CLIPLoaderEncodeQwenImageEdit":["CONDITIONING","CONDITIONING"],
         "VAEEncode":["LATENT"],"VAEDecode":["IMAGE"],"SaveImage":[],"ControlNetLoader":["CONTROL_NET"],
         "ControlNetApplyAdvanced":["CONDITIONING","CONDITIONING"],
         "IPAdapterUnifiedLoader":["MODEL","ipadapter"],"IPAdapter":["MODEL"],
         "EmptyLatentImage":["LATENT"]}
    I = {"KSampler":["model","positive","negative","latent_image"],"CLIPTextEncode":["clip"],
         "VAEEncode":["pixels","vae"],"VAEDecode":["samples","vae"],"SaveImage":["images"],
         "ControlNetApplyAdvanced":["positive","negative","control_net","image"],
         "IPAdapterUnifiedLoader":["model"],"IPAdapter":["model","ipadapter","image"],
         "ImageScaleToTotalPixels":["image"],"CLIPLoaderEncodeQwenImageEdit":["clip"]}
    T = {"model":"MODEL","positive":"CONDITIONING","negative":"CONDITIONING","latent_image":"LATENT",
         "clip":"CLIP","pixels":"IMAGE","samples":"LATENT","vae":"VAE","images":"IMAGE",
         "control_net":"CONTROL_NET","image":"IMAGE","ipadapter":"IPADAPTER"}
    S = {"ipadapter":1}
    C = {i*320:0 for i in range(8)}
    nodes, links, lid = [], [], 0; lm = {}
    for nid,n in api.items():
        for s in I.get(n["class_type"],[]):
            src = n["inputs"].get(s)
            if src:
                lid+=1; lm[(nid,s)]=lid
                links.append([lid,int(src[0]),S.get(s,src[1]),int(nid),0,T[s]])
    for nid,n in api.items():
        ct=n["class_type"]
        if ct not in O: raise SystemExit(f"НЕИЗВЕСТНАЯ НОДА: {ct} — добавь в конвертер!")
        col=list(C)[int(nid)%8]; y=C[col]; C[col]+=300
        nodes.append({"id":int(nid),"type":ct,"pos":[col,y],"size":[300,160],"flags":{},
            "order":int(nid),"mode":0,
            "inputs":[{"name":s,"type":T[s],"link":lm[(nid,s)]} for s in I.get(ct,[]) if (nid,s) in lm],
            "outputs":[{"name":t,"type":t,"links":None} for t in O[ct]],
            "properties":{"Node name for S&R":ct},
            "widgets_values":W.get(ct,lambda i:[])(n["inputs"])})
    om={}
    for nid,n in api.items():
        for i in range(len(O[n["class_type"]])): om[(nid,i)]=[]
    for (t,s),l in lm.items():
        src=api[t]["inputs"][s]; om[(src[0],S.get(s,src[1]))].append(l)
    for nd in nodes:
        for i,o in enumerate(nd["outputs"]): o["links"]=om.get((str(nd["id"]),i)) or None
    return {"last_node_id":max(int(x) for x in api),"last_link_id":lid,"nodes":nodes,
            "links":links,"groups":[],"config":{},"extra":{},"version":0.4}

for f in sorted(os.listdir(wdir)):
    if not f.endswith(".json"): continue
    api = json.load(open(os.path.join(wdir,f)))
    if "nodes" in api:  # уже UI
        continue
    ui = api2ui(api)
    out = os.path.join(uidir, f)
    json.dump(ui, open(out,"w"), ensure_ascii=False)
    print(f"{f}: UI обновлён ({len(ui['nodes'])} нод)")
EOF
echo "=== СИНК ЗАВЕРШЁН $(date '+%H:%M:%S') ==="