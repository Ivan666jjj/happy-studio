#!/usr/bin/env python3
"""把一次冒烟测试的产物整理成 App 的 projects.json + 资源目录，方便直接打开 App 演示。"""
import argparse
import json
import os
import shutil
import time
import uuid


def ms(ts=None):
    return int((ts if ts is not None else time.time()) * 1000)


def short(uid):
    return uid.replace("-", "").upper()[:8]


def build_film_prompt(plan, max_duration=45):
    shots = sorted(plan.get("shots") or [], key=lambda s: s.get("index", 0))
    lines = []
    cursor = 0
    for i, shot in enumerate(shots):
        remaining = max_duration - cursor
        if remaining < 2:
            break
        d = int(round(float(shot.get("duration", 5) or 5)))
        if d < 2:
            d = 5
        d = min(d, remaining)
        if remaining - d == 1:
            d = remaining
        start, end = cursor, cursor + d
        line = f"{start}–{end}s｜镜头{i + 1} {shot.get('title', '')}：{shot.get('videoPrompt', '')}"
        dia = (shot.get("dialogue") or "").strip()
        if dia:
            line += f"；对白：“{dia}”"
        lines.append(line)
        cursor = end
        if cursor >= max_duration:
            break
    total = max(2, cursor)
    parts = [
        f"生成一条 {total} 秒的电影感音乐短片（MV），多镜头叙事、连续剪辑，角色与画面风格统一。",
        "镜头安排（按时间顺序连贯推进，镜头之间自然衔接）：",
    ] + ["· " + l for l in lines]
    notes = ["角色外观与场景风格参考所给图片，各镜头保持同一人物面部、发型与服装。"]
    if plan.get("style"):
        notes.append(f"视觉风格：{plan['style']}。")
    notes.append(
        "声音：原生音画，使用参考音频（主题曲《" + plan.get("songTitle", "") + "》）作为配乐，音乐节奏与镜头切换对齐，环境声与对白按镜头描述同步。"
    )
    notes.append("画面无文字、无水印、无 logo；结尾干净收束。")
    parts.append("\n".join(notes))
    return "\n\n".join(parts), total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("smoke_dir")
    ap.add_argument("--root", default=os.path.expanduser("~/Library/Application Support/HappyStudio"))
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    smoke = os.path.abspath(args.smoke_dir)
    plan = json.load(open(os.path.join(smoke, "plan.json"), encoding="utf-8"))
    manifest = json.load(open(os.path.join(smoke, "manifest.json"), encoding="utf-8"))

    data_dir = os.path.join(args.root, "studio-data")
    projects_dir = os.path.join(data_dir, "projects")
    os.makedirs(projects_dir, exist_ok=True)

    old_projects = os.path.join(data_dir, "projects.json")
    if os.path.exists(old_projects) and not args.force:
        try:
            existing = json.load(open(old_projects, encoding="utf-8"))
            has_assets = any(p.get("plan") and (p.get("images") or p.get("videos")) for p in existing)
            if has_assets:
                print("已有带作品的项目，跳过（--force 可覆盖）")
                return
        except Exception:
            pass
    if os.path.exists(old_projects):
        backup = old_projects + f".bak-{int(time.time())}"
        shutil.copyfile(old_projects, backup)
        print("已备份原 projects.json ->", backup)

    pid = str(uuid.uuid4()).upper()
    pdir = os.path.join(projects_dir, pid)
    os.makedirs(pdir, exist_ok=True)

    def copy_asset(name, dest_name):
        src = os.path.join(smoke, name)
        if not os.path.exists(src):
            return None
        dst = os.path.join(pdir, dest_name)
        shutil.copyfile(src, dst)
        return dst

    song_mp3 = copy_asset("song.mp3", "song.mp3")
    song_wav = copy_asset("song.wav", "song.wav")

    char_id = str(uuid.uuid4()).upper()
    kf_id = str(uuid.uuid4()).upper()
    char_path = copy_asset("character.png", f"character_{short(char_id)}.png")
    kf_path = copy_asset("keyframe.png", f"keyframe_{short(kf_id)}.png")

    vid_id = str(uuid.uuid4()).upper()
    mv_path = copy_asset("mv.mp4", f"shot1_firstFrame_{short(vid_id)}.mp4")
    now = ms()

    character = (plan.get("characters") or [{}])[0]
    shots = plan.get("shots") or []
    song_info = manifest.get("song", {})
    video_info = manifest.get("video", {})

    # derive scenes for legacy plans (same rule as StoryPlan.normalize)
    style_text = plan.get("style") or ""
    if not plan.get("scenes"):
        mapping = {}
        scenes_plan = []
        nxt = 1
        for shot in shots:
            text = (shot.get("scene") or "").strip() or f"场景 {nxt}"
            if text in mapping:
                shot["scene"] = mapping[text]
                continue
            short_name = text if (len(text) <= 16 and "，" not in text and "。" not in text) else f"场景 {nxt}"
            nxt += 1
            mapping[text] = short_name
            shot["scene"] = short_name
            scenes_plan.append({
                "id": str(uuid.uuid4()).upper(),
                "name": short_name,
                "description": text,
                "imagePrompt": f"{text}，{style_text or '电影感画面'}，场景概念图，广角环境展示，光影氛围统一，高清细节，画面无文字、无水印",
            })
        plan["scenes"] = scenes_plan

    scenes_assets = []
    for sc in plan.get("scenes") or []:
        sprompt = (sc.get("imagePrompt") or "").strip()
        if not sprompt:
            sprompt = f"{sc.get('description') or sc.get('name')}，{style_text}，场景概念图，广角环境展示，画面无文字、无水印"
        if "无水印" not in sprompt:
            sprompt += "，画面无文字、无水印"
        scenes_assets.append({
            "id": str(uuid.uuid4()).upper(),
            "name": sc.get("name", "场景"),
            "prompt": sprompt,
            "status": "idle",
            "updatedAt": now,
        })

    song = {
        "status": "succeeded" if song_mp3 else "idle",
        "taskId": song_info.get("taskId", ""),
        "audioPath": song_mp3 or "",
        "rawPath": song_wav or "",
        "title": plan.get("songTitle", ""),
        "prompt": plan.get("songPrompt", ""),
        "lyrics": plan.get("lyrics", ""),
        "duration": song_info.get("duration", 0),
        "model": "happyshrimp-2.0",
        "updatedAt": now,
    }

    images = []
    if char_path:
        images.append({
            "id": char_id,
            "kind": "character",
            "name": character.get("name", "主角"),
            "prompt": (manifest.get("characterImage") or {}).get("prompt", ""),
            "path": char_path,
            "status": "succeeded",
            "model": manifest.get("models", {}).get("image", "qwen-image-2.1-turbo"),
            "updatedAt": now,
        })
    if kf_path:
        images.append({
            "id": kf_id,
            "kind": "keyframe",
            "name": f"镜头 1 · {shots[0].get('title', '主镜头') if shots else '主镜头'}",
            "prompt": (manifest.get("keyframe") or {}).get("prompt", ""),
            "referenceImageId": char_id,
            "shotIndex": 0,
            "path": kf_path,
            "status": "succeeded",
            "model": manifest.get("models", {}).get("image", "qwen-image-2.1-turbo"),
            "updatedAt": now,
        })

    def extra_video(key, filename, title, mode, shot_index, use_in_final, extra=None):
        info = manifest.get(key) or {}
        path = copy_asset(filename, f"{filename.replace('.mp4', '')}_{short(str(uuid.uuid4()))}.mp4")
        if not path or not info:
            return None
        asset = {
            "id": str(uuid.uuid4()).upper(),
            "shotIndex": shot_index,
            "title": title,
            "prompt": info.get("prompt", ""),
            "mode": mode,
            "useInFinal": use_in_final,
            "firstFrameSource": "auto",
            "path": path,
            "status": "succeeded",
            "taskId": info.get("taskId", ""),
            "resolution": info.get("resolution", "480P"),
            "duration": int(round(info.get("duration", 2))) if info.get("duration") else 2,
            "model": manifest.get("models", {}).get("video", "happywan"),
            "updatedAt": now,
        }
        if extra:
            asset.update(extra)
        return asset

    extras = []
    ev = extra_video("edit", "edit.mp4", "Wan 视频编辑 · 红色风衣", "edit", 0, False, {"sourceVideoURL": "local:" + vid_id})
    if ev:
        extras.append(ev)
    rv = extra_video("reference", "reference.mp4", "Wan 全模态参考 · 图 + 主题曲", "reference", 1, True, {})
    if rv:
        extras.append(rv)
    fl = extra_video("firstLast", "firstlast.mp4", "Wan 首尾帧 · 场景 → 人物", "firstLast", 2, True, {"lastFrameImageId": char_id, "firstFrameImageId": kf_id})
    if fl:
        extras.append(fl)

    videos = []
    for i, shot in enumerate(shots):
        title = f"镜头 {i + 1} · {shot.get('title', '镜头')}"
        prompt = shot.get("videoPrompt", "")
        prompt = prompt + "。以首帧为起点自然展开，镜头运动连贯，角色面部与服装保持一致，环境声与画面匹配，画面无文字、无水印。"
        if i == 0 and mv_path:
            videos.append({
                "id": vid_id,
                "shotIndex": 0,
                "title": title,
                "prompt": video_info.get("prompt", prompt),
                "firstFrameImageId": kf_id,
                "mode": "firstFrame",
                "useInFinal": True,
                "firstFrameSource": "auto",
                "remoteURL": video_info.get("remoteURL", ""),
                "path": mv_path,
                "status": "succeeded",
                "taskId": video_info.get("taskId", ""),
                "resolution": video_info.get("resolution", "480P"),
                "duration": int(round(video_info.get("duration", 2))),
                "model": manifest.get("models", {}).get("video", "happywan"),
                "updatedAt": now,
            })
        else:
            videos.append({
                "id": str(uuid.uuid4()).upper(),
                "shotIndex": i,
                "title": title,
                "prompt": prompt,
                "mode": "firstFrame",
                "useInFinal": True,
                "firstFrameSource": "auto",
                "status": "idle",
                "updatedAt": now,
            })
    videos = extras + videos

    # ---- film (HappyWan multi-shot one-shot) ----
    film_info = manifest.get("film") or {}
    film_path = None
    if film_info and os.path.exists(os.path.join(smoke, "film.mp4")):
        film_path = copy_asset("film.mp4", f"film_{short(str(uuid.uuid4()))}.mp4")
    if film_info and film_path:
        film = {
            "status": "succeeded",
            "prompt": film_info.get("prompt", ""),
            "ratio": "16:9",
            "duration": int(round(film_info.get("actualDuration") or film_info.get("requestedDuration") or 30)),
            "resolution": film_info.get("resolution", "480P"),
            "model": manifest.get("models", {}).get("video", "happywan"),
            "path": film_path,
            "taskId": film_info.get("taskId", ""),
            "updatedAt": now,
        }
    else:
        prompt, total = build_film_prompt(plan, 45)
        film = {"status": "idle", "prompt": prompt, "ratio": "16:9", "duration": total, "updatedAt": now}

    # ---- final cut (assembled local demo: mv + reference + firstlast) ----
    asm = manifest.get("assemble") or {}
    final_cut = None
    if asm and os.path.exists(os.path.join(smoke, "final_demo.mp4")):
        fc_path = copy_asset("final_demo.mp4", "final.mp4")
        final_cut = {
            "status": "succeeded",
            "path": fc_path,
            "clipCount": asm.get("clipCount", 3),
            "duration": asm.get("duration", 0),
            "usedSong": asm.get("usedSong", True),
            "transition": asm.get("transition", "fade"),
            "updatedAt": now,
        }

    project = {
        "id": pid,
        "title": plan.get("title") or manifest.get("title") or "夏夜天台",
        "idea": manifest.get("idea", ""),
        "style": plan.get("style") or manifest.get("style", ""),
        "createdAt": ms(),
        "updatedAt": now,
        "plan": plan,
        "song": song,
        "images": images,
        "scenes": scenes_assets,
        "videos": videos,
    }
    if film:
        project["film"] = film
    if final_cut:
        project["finalCut"] = final_cut

    with open(old_projects, "w", encoding="utf-8") as f:
        json.dump([project], f, ensure_ascii=False, indent=2)

    settings_path = os.path.join(data_dir, "settings.json")
    if not os.path.exists(settings_path):
        settings = {
            "workspaceId": "",
            "musicBaseUrl": "https://cn-beijing.maas.qianwenaiapi.com",
            "videoBaseUrl": "https://cn-beijing.maas.qianwenaiapi.com",
            "textBaseUrl": "https://dashscope.aliyuncs.com/compatible-mode/v1",
            "textModel": "qwen3.8-flash",
            "imageBaseUrl": "https://dashscope.aliyuncs.com/api/v1",
            "imageModel": "qwen-image-2.1-turbo",
            "videoModel": "happywan",
            "videoResolution": "480P",
            "videoDuration": 5,
            "watermark": True,
        }
        with open(settings_path, "w", encoding="utf-8") as f:
            json.dump(settings, f, ensure_ascii=False, indent=2)

    print("已写入项目：", project["title"], "| 视频资产：", len(videos), "| 图片：", len(images),
          "| film:", film.get("status"), "| finalCut:", (final_cut or {}).get("status", "none"))
    print("数据目录：", data_dir)


if __name__ == "__main__":
    main()
