///|
/// Extract the basename from a Windows (`\`) or POSIX (`/`) filesystem path.
fn ci_path_basename(path : String) -> String {
  let chars : Array[Char] = []
  let mut last_sep = -1
  let mut idx = 0
  for ch in path {
    chars.push(ch)
    if ch == '/' || ch == '\\' {
      last_sep = idx
    }
    idx = idx + 1
  }
  if last_sep < 0 || last_sep + 1 >= chars.length() {
    return path
  }
  let sb = StringBuilder()
  for i in (last_sep + 1)..<chars.length() {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Format a byte count into a compact human-readable string (`B`, `KB`, `MB`).
fn ci_format_bytes(sz : Int64) -> String {
  if sz < 1024L {
    "\{sz} B"
  } else if sz < 1048576L {
    let kb10 = sz * 10L / 1024L
    "\{kb10 / 10L}.\{kb10 % 10L} KB"
  } else {
    let mb10 = sz * 10L / 1048576L
    "\{mb10 / 10L}.\{mb10 % 10L} MB"
  }
}

///|
/// Append paths from an OS file dialog or drag-and-drop event into an Upload list,
/// reading real file sizes and bytes via `@platform_shell`.
fn ci_ingest_real_paths(
  ctx : @core.StudioContext,
  paths : Array[String],
  files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]],
  file_blobs : Map[String, Bytes],
  seq : @ui_reactive.Signal[Int32],
  initial_status~ : @ui_widgets.UploadFileStatus = @ui_widgets.UploadFileStatus::Done,
  from_drop~ : Bool = false,
) -> Unit {
  if paths.is_empty() {
    return
  }
  let added : Array[@ui_widgets.UploadFileItem] = []
  let mut total_bytes = 0L
  let progress : Float = match initial_status {
    @ui_widgets.UploadFileStatus::Done => (1.0 : Float)
    _ => (0.0 : Float)
  }
  for p in paths {
    let id_num = seq.peek()
    seq.set(id_num + 1)
    let item_id = "real-file-\{id_num}"
    let name = ci_path_basename(p)
    let raw_bytes = @platform_shell.read_file_bytes(p)
    let sz : Int64 = match @platform_shell.file_size(p) {
      Some(s) => s
      None =>
        match raw_bytes {
          Some(b) => b.length().to_int64()
          None => 0L
        }
    }
    total_bytes = total_bytes + sz
    if raw_bytes is Some(b) {
      file_blobs[item_id] = b
    }
    added.push(
      @ui_widgets.UploadFileItem::new(
        id=item_id,
        name~,
        size_bytes=sz,
        progress~,
        status=initial_status,
        path=p,
      ),
    )
  }
  files.update(fn(arr) {
    let next = arr.copy()
    for item in added {
      next.push(item)
    }
    next
  })
  let n = added.length()
  let size_label = ci_format_bytes(total_bytes)
  ctx.message(
    if from_drop {
      ci_pick(
        ctx.is_zh_peek(),
        "已从系统拖入 \{n} 个本地文件（\{size_label}）",
        "Dropped \{n} local file(s) (\{size_label})",
      )
    } else {
      ci_pick(
        ctx.is_zh_peek(),
        "已从本地选择 \{n} 个文件（\{size_label}）",
        "Added \{n} local file(s) (\{size_label})",
      )
    },
    variant=@ui_widgets.ToastVariant::Success,
  )
}

///|
/// Open the native OS multi-file picker dialog via `@platform_shell.open_files_dialog`
/// and ingest selected files into `files` and `file_blobs`.
fn ci_pick_real_files_dialog(
  ctx : @core.StudioContext,
  title~ : String,
  files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]],
  file_blobs : Map[String, Bytes],
  seq : @ui_reactive.Signal[Int32],
  initial_status~ : @ui_widgets.UploadFileStatus = @ui_widgets.UploadFileStatus::Done,
) -> Unit {
  let caps = @platform_shell.shell_capabilities()
  let res = @platform_shell.open_files_dialog(
    options=@platform_shell.FileDialogOptions::default(title~),
  )
  match res {
    @platform_shell.FileDialogResult::Selected(paths) =>
      ci_ingest_real_paths(ctx, paths, files, file_blobs, seq, initial_status~)
    @platform_shell.FileDialogResult::Cancelled =>
      if !caps.file_dialogs {
        ctx.message(
          ci_pick(
            ctx.is_zh_peek(),
            "当前运行环境未挂载原生文件对话框（Headless 模式）",
            "Native OS file dialog is unavailable in headless mode",
          ),
          variant=@ui_widgets.ToastVariant::Info,
        )
      }
  }
}

///|
/// Remove an upload file entry by `id` from both the reactive list and cached bytes map.
fn ci_remove_upload_item(
  files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]],
  file_blobs : Map[String, Bytes],
  target_id : String,
) -> Unit {
  file_blobs.remove(target_id)
  files.update(fn(arr) {
    let out : Array[@ui_widgets.UploadFileItem] = []
    for item in arr {
      if item.id != target_id {
        out.push(item)
      }
    }
    out
  })
}

///|
/// Save an uploaded or pre-populated file item to disk via `@platform_shell.save_file_dialog`
/// and `@platform_shell.write_file_bytes` / `write_file_text`.
fn ci_download_real_file(
  ctx : @core.StudioContext,
  item : @ui_widgets.UploadFileItem,
  file_blobs : Map[String, Bytes],
) -> Unit {
  let caps = @platform_shell.shell_capabilities()
  let title = ci_pick(ctx.is_zh_peek(), "选择保存位置", "Save File As")
  let res = @platform_shell.save_file_dialog(
    options=@platform_shell.FileDialogOptions::default(
      title~,
      default_name=item.name,
    ),
  )
  match res {
    @platform_shell.FileDialogResult::Selected(paths) =>
      if paths.length() > 0 {
        let dest = paths[0]
        let ok = match file_blobs.get(item.id) {
          Some(data) => @platform_shell.write_file_bytes(dest, data)
          None =>
            match @platform_shell.read_file_bytes(item.path) {
              Some(data) => @platform_shell.write_file_bytes(dest, data)
              None => {
                let sample = "# Kaguya Studio Upload Sample\nname: \{item.name}\nid: \{item.id}\nsize_bytes: \{item.size_bytes}\n"
                @platform_shell.write_file_text(dest, sample)
              }
            }
        }
        if ok {
          ctx.message(
            ci_pick(
              ctx.is_zh_peek(),
              "文件已保存至：\{dest}",
              "Saved file to: \{dest}",
            ),
            variant=@ui_widgets.ToastVariant::Success,
          )
        } else {
          ctx.message(
            ci_pick(
              ctx.is_zh_peek(),
              "写入文件失败：\{dest}",
              "Failed to write file: \{dest}",
            ),
            variant=@ui_widgets.ToastVariant::Danger,
          )
        }
      }
    @platform_shell.FileDialogResult::Cancelled =>
      if !caps.file_dialogs {
        ctx.message(
          ci_pick(
            ctx.is_zh_peek(),
            "当前运行环境未挂载原生保存对话框（Headless 模式）",
            "Native OS save dialog is unavailable in headless mode",
          ),
          variant=@ui_widgets.ToastVariant::Info,
        )
      }
  }
}

///|
/// Showcase page for `@ui_widgets.upload` wired to REAL `@platform_shell` native OS dialogs & disk I/O.
fn render_upload_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let file_blobs : Map[String, Bytes] = Map([])
  let upload_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(10)

  let basic_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let dragger_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let manual_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="man-1",
        name="release_notes.md",
        size_bytes=24576L,
        progress=(0.0 : Float),
        status=@ui_widgets.UploadFileStatus::Pending,
      ),
    ],
  )
  let controlled_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="ctrl-1",
        name="kaguya_studio_v0.1.exe",
        size_bytes=14820400L,
        progress=(1.0 : Float),
        status=@ui_widgets.UploadFileStatus::Done,
      ),
      @ui_widgets.UploadFileItem::new(
        id="ctrl-2",
        name="shader_atlas_4k.png",
        size_bytes=4291200L,
        progress=(0.64 : Float),
        status=@ui_widgets.UploadFileStatus::Uploading,
      ),
      @ui_widgets.UploadFileItem::new(
        id="ctrl-3",
        name="corrupted_trace.bin",
        size_bytes=819200L,
        progress=(0.35 : Float),
        status=@ui_widgets.UploadFileStatus::Error,
        error_msg="Checksum mismatch (CRC32)",
      ),
      @ui_widgets.UploadFileItem::new(
        id="ctrl-4",
        name="pending_bundle.zip",
        size_bytes=2048000L,
        progress=(0.0 : Float),
        status=@ui_widgets.UploadFileStatus::Pending,
      ),
    ],
  )
  let download_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="dl-1",
        name="kaguya_manifest.json",
        size_bytes=4096L,
        progress=(1.0 : Float),
        status=@ui_widgets.UploadFileStatus::Done,
      ),
      @ui_widgets.UploadFileItem::new(
        id="dl-2",
        name="theme_tokens_emerald.md",
        size_bytes=8192L,
        progress=(1.0 : Float),
        status=@ui_widgets.UploadFileStatus::Done,
      ),
    ],
  )

  // 1. Basic Button Upload
  let basic_code =
    #|let files = @ui_reactive.use_signal([])
    #|@ui_widgets.upload(
    #|  files,
    #|  trigger_mode=@ui_widgets.UploadTriggerMode::Button("上传文件"),
    #|  on_pick=fn() {
    #|    match @platform_shell.open_files_dialog() {
    #|      @platform_shell.FileDialogResult::Selected(paths) => ...
    #|      @platform_shell.FileDialogResult::Cancelled => ()
    #|    }
    #|  },
    #|  on_remove=fn(id) { ... },
    #|)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "基础用法（原生文件选择）", "Basic Button Upload",
    ),
    description=ci_pick(
      zh, "Naive UI 按钮触发模式：点击按钮调用 @platform_shell.open_files_dialog 唤起真实操作系统多文件选择对话框，读取真实字节大小与内容并渲染下方曲别针文件列表。",
      "Naive UI button trigger wired to @platform_shell.open_files_dialog: opens the real OS multi-file picker, reads actual file sizes & bytes, and renders the paperclip file list below.",
    ),
    code=basic_code,
    test_id="demo-upload-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.upload(
          basic_files,
          trigger_mode=@ui_widgets.UploadTriggerMode::Button(
            ci_pick(zh, "上传文件", "Upload File"),
          ),
          test_id="upload-basic-widget",
          on_pick=fn() {
            ci_pick_real_files_dialog(
              ctx,
              title=ci_pick(
                ctx.is_zh_peek(),
                "选择要上传的文件",
                "Select Files to Upload",
              ),
              basic_files,
              file_blobs,
              upload_seq,
            )
          },
          on_drop_paths=fn(paths) {
            ci_ingest_real_paths(
              ctx,
              paths,
              basic_files,
              file_blobs,
              upload_seq,
              from_drop=true,
            )
          },
          on_remove=fn(id) {
            ci_remove_upload_item(basic_files, file_blobs, id)
          },
        ),
        ci_readout_chip(
          fn() {
            let n = basic_files.get().length()
            if ctx.is_zh() {
              "已选本地文件：\{n} 个"
            } else {
              "Selected local files: \{n}"
            }
          },
          test_id="upload-basic-count",
        ),
      ])
    },
  )

  // 2. Dragger Panel (Real OS File Drag-and-Drop + Download back to disk)
  let dragger_code =
    #|@ui_widgets.upload(
    #|  files,
    #|  trigger_mode=@ui_widgets.UploadTriggerMode::Dragger,
    #|  show_download_button=true,
    #|  dragger_title="点击或者直接从系统文件夹拖动文件到此处",
    #|  dragger_subtitle="支持 Windows 资源管理器 / macOS Finder / Linux 文件管理器原生拖放",
    #|  on_pick=fn() { /* @platform_shell.open_files_dialog */ },
    #|  on_drop_paths=fn(paths) {
    #|    // Read real @platform_shell.file_size + read_file_bytes
    #|  },
    #|  on_download=fn(item) {
    #|    // Save dropped bytes via @platform_shell.save_file_dialog + write_file_bytes
    #|  },
    #|)
  let dragger_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "原生系统文件拖拽上传", "Native OS Drag-and-Drop Dragger",
    ),
    description=ci_pick(
      zh, "支持直接从 Windows 资源管理器、macOS Finder 或 Linux 文件管理器将文件拖入虚线框（自动显示系统复制光标与虚线边框高亮），通过 @platform_shell.file_size 与 read_file_bytes 读取真实大小和字节内容，并可直接点击下载按钮保存到磁盘。",
      "Drag files directly from Windows Explorer, macOS Finder, or Linux file managers onto the dashed zone (native copy cursor + dashed hover highlight). Loads real file_size and read_file_bytes so you can immediately save any dropped file back to disk via Download.",
    ),
    code=dragger_code,
    test_id="demo-upload-dragger",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.upload(
          dragger_files,
          trigger_mode=@ui_widgets.UploadTriggerMode::Dragger,
          show_download_button=true,
          dragger_title=ci_pick(
            zh, "点击或者拖动系统文件到该区域上传", "Click or drag OS files here to upload",
          ),
          dragger_subtitle=ci_pick(
            zh, "直接从 Windows 资源管理器 / macOS Finder / Linux 文件管理器拖入，支持真实字节读取与另存下载",
            "Drop directly from Windows Explorer, macOS Finder, or Linux file manager — reads real bytes and supports Save As download.",
          ),
          test_id="upload-dragger-widget",
          on_pick=fn() {
            ci_pick_real_files_dialog(
              ctx,
              title=ci_pick(
                ctx.is_zh_peek(),
                "选择要拖入上传的文件",
                "Select Files to Upload",
              ),
              dragger_files,
              file_blobs,
              upload_seq,
            )
          },
          on_drop_paths=fn(paths) {
            ci_ingest_real_paths(
              ctx,
              paths,
              dragger_files,
              file_blobs,
              upload_seq,
              from_drop=true,
            )
          },
          on_download=fn(item) { ci_download_real_file(ctx, item, file_blobs) },
          on_remove=fn(id) {
            ci_remove_upload_item(dragger_files, file_blobs, id)
          },
        ),
        ci_readout_chip(
          fn() {
            let list = dragger_files.get()
            let mut total = 0L
            for it in list {
              total = total + it.size_bytes
            }
            if ctx.is_zh() {
              "拖入/选取文件：\{list.length()} 个 · 合计 \{ci_format_bytes(total)}"
            } else {
              "Dropped/Picked: \{list.length()} file(s) · \{ci_format_bytes(total)}"
            }
          },
          test_id="upload-dragger-count",
        ),
      ])
    },
  )

  // 3. Manual Submit (default_upload=false)
  let manual_code =
    #|@ui_widgets.upload(
    #|  pending_files,
    #|  trigger_mode=@ui_widgets.UploadTriggerMode::Button("选择文件"),
    #|  default_upload=false,
    #|  submit_label="上传文件",
    #|  on_pick=fn() { /* append as UploadFileStatus::Pending */ },
    #|  on_submit=fn() { /* transition Pending -> Done */ },
    #|)
  let manual_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "非受控手动提交", "Manual Submit"),
    description=ci_pick(
      zh, "设置 default_upload=false 后，从系统对话框选取的文件先以 Pending 状态暂存列表，点击“上传文件”按钮后统一执行 on_submit 转为完成态。",
      "With default_upload=false, picked files stage in Pending status until you explicitly click the submit button to run on_submit.",
    ),
    code=manual_code,
    test_id="demo-upload-manual",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.upload(
          manual_files,
          trigger_mode=@ui_widgets.UploadTriggerMode::Button(
            ci_pick(zh, "选择文件", "Select Files"),
          ),
          default_upload=false,
          submit_label=ci_pick(zh, "上传文件", "Upload Files"),
          test_id="upload-manual-widget",
          on_pick=fn() {
            ci_pick_real_files_dialog(
              ctx,
              title=ci_pick(
                ctx.is_zh_peek(),
                "选择待提交文件",
                "Select Files for Manual Upload",
              ),
              manual_files,
              file_blobs,
              upload_seq,
              initial_status=@ui_widgets.UploadFileStatus::Pending,
            )
          },
          on_submit=fn() {
            let mut count = 0
            manual_files.update(fn(arr) {
              let out : Array[@ui_widgets.UploadFileItem] = []
              for item in arr {
                if item.status == @ui_widgets.UploadFileStatus::Pending {
                  count = count + 1
                  out.push({
                    ..item,
                    progress: (1.0 : Float),
                    status: @ui_widgets.UploadFileStatus::Done,
                  })
                } else {
                  out.push(item)
                }
              }
              out
            })
            if count > 0 {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "已提交 \{count} 个待上传文件",
                  "Uploaded \{count} pending file(s)",
                ),
                variant=@ui_widgets.ToastVariant::Success,
              )
            } else {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "当前没有待上传（Pending）文件",
                  "No pending files to upload",
                ),
                variant=@ui_widgets.ToastVariant::Info,
              )
            }
          },
          on_remove=fn(id) {
            ci_remove_upload_item(manual_files, file_blobs, id)
          },
        ),
      ])
    },
  )

  // 4. Controlled File List
  let controlled_code =
    #|let files = @ui_reactive.use_signal([
    #|  @ui_widgets.UploadFileItem::new(id="1", name="release.exe", size_bytes=14820400L, progress=1.0, status=@ui_widgets.UploadFileStatus::Done),
    #|  @ui_widgets.UploadFileItem::new(id="2", name="atlas.png", size_bytes=4291200L, progress=0.64, status=@ui_widgets.UploadFileStatus::Uploading),
    #|  @ui_widgets.UploadFileItem::new(id="3", name="trace.bin", size_bytes=819200L, progress=0.35, status=@ui_widgets.UploadFileStatus::Error, error_msg="CRC32 mismatch"),
    #|])
    #|@ui_widgets.upload(files, trigger_mode=@ui_widgets.UploadTriggerMode::Button("添加文件"), on_remove=fn(id) { ... })
  let controlled_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "受控的文件列表", "Controlled File List"),
    description=ci_pick(
      zh, "同时展示 Done（成功）、Uploading（进度条）、Error（错误态）与 Pending（待上传）四种状态，支持移除、推进进度与一键重置。",
      "Demonstrates Done, Uploading (progress bar), Error, and Pending statuses simultaneously with item removal, progress stepping, and reset actions.",
    ),
    code=controlled_code,
    test_id="demo-upload-controlled",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.upload(
          controlled_files,
          trigger_mode=@ui_widgets.UploadTriggerMode::Button(
            ci_pick(zh, "从本地添加", "Pick Local File"),
          ),
          max_files=8,
          test_id="upload-controlled-widget",
          on_pick=fn() {
            ci_pick_real_files_dialog(
              ctx,
              title=ci_pick(
                ctx.is_zh_peek(),
                "选择要添加的文件",
                "Pick Local Files",
              ),
              controlled_files,
              file_blobs,
              upload_seq,
            )
          },
          on_remove=fn(id) {
            ci_remove_upload_item(controlled_files, file_blobs, id)
          },
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "推进进度 +25%", "Advance +25%"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="upload-ctrl-advance",
              on_click=fn() {
                controlled_files.update(fn(arr) {
                  let out : Array[@ui_widgets.UploadFileItem] = []
                  for item in arr {
                    if item.status == @ui_widgets.UploadFileStatus::Uploading {
                      let next_p = item.progress + (0.25 : Float)
                      if next_p >= (1.0 : Float) {
                        out.push({
                          ..item,
                          progress: (1.0 : Float),
                          status: @ui_widgets.UploadFileStatus::Done,
                        })
                      } else {
                        out.push({ ..item, progress: next_p, })
                      }
                    } else {
                      out.push(item)
                    }
                  }
                  out
                })
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "重置示例", "Reset Sample"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="upload-ctrl-reset",
              on_click=fn() {
                controlled_files.set([
                  @ui_widgets.UploadFileItem::new(
                    id="ctrl-1",
                    name="kaguya_studio_v0.1.exe",
                    size_bytes=14820400L,
                    progress=(1.0 : Float),
                    status=@ui_widgets.UploadFileStatus::Done,
                  ),
                  @ui_widgets.UploadFileItem::new(
                    id="ctrl-2",
                    name="shader_atlas_4k.png",
                    size_bytes=4291200L,
                    progress=(0.64 : Float),
                    status=@ui_widgets.UploadFileStatus::Uploading,
                  ),
                  @ui_widgets.UploadFileItem::new(
                    id="ctrl-3",
                    name="corrupted_trace.bin",
                    size_bytes=819200L,
                    progress=(0.35 : Float),
                    status=@ui_widgets.UploadFileStatus::Error,
                    error_msg="Checksum mismatch (CRC32)",
                  ),
                  @ui_widgets.UploadFileItem::new(
                    id="ctrl-4",
                    name="pending_bundle.zip",
                    size_bytes=2048000L,
                    progress=(0.0 : Float),
                    status=@ui_widgets.UploadFileStatus::Pending,
                  ),
                ])
              },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  // 5. Download & Save to Disk
  let download_code =
    #|@ui_widgets.upload(
    #|  files,
    #|  trigger_mode=@ui_widgets.UploadTriggerMode::Button("上传并缓存文件"),
    #|  show_download_button=true,
    #|  on_pick=fn() { /* read bytes via @platform_shell.read_file_bytes */ },
    #|  on_download=fn(item) {
    #|    match @platform_shell.save_file_dialog(
    #|      options=@platform_shell.FileDialogOptions::default(default_name=item.name),
    #|    ) {
    #|      @platform_shell.FileDialogResult::Selected(paths) =>
    #|        let _ = @platform_shell.write_file_bytes(paths[0], bytes)
    #|      @platform_shell.FileDialogResult::Cancelled => ()
    #|    }
    #|  },
    #|)
  let download_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "下载文件（真实保存到本地磁盘）", "Download & Save to Disk",
    ),
    description=ci_pick(
      zh, "开启 show_download_button=true 后，点击文件行右侧的下载按钮将唤起系统原生 Save File 对话框，并通过 @platform_shell.write_file_bytes 将真实字节写入本地磁盘。",
      "Enable show_download_button=true so clicking the download button opens the native OS Save File dialog and writes real bytes to disk via @platform_shell.write_file_bytes.",
    ),
    code=download_code,
    test_id="demo-upload-download",
    fn() {
      @ui_widgets.upload(
        download_files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Button(
          ci_pick(zh, "上传本地文件", "Upload Local File"),
        ),
        show_download_button=true,
        test_id="upload-download-widget",
        on_pick=fn() {
          ci_pick_real_files_dialog(
            ctx,
            title=ci_pick(
              ctx.is_zh_peek(),
              "选择文件以测试下载保存",
              "Pick Local File to Test Save",
            ),
            download_files,
            file_blobs,
            upload_seq,
          )
        },
        on_drop_paths=fn(paths) {
          ci_ingest_real_paths(
            ctx,
            paths,
            download_files,
            file_blobs,
            upload_seq,
            from_drop=true,
          )
        },
        on_download=fn(item) { ci_download_real_file(ctx, item, file_blobs) },
        on_remove=fn(id) {
          ci_remove_upload_item(download_files, file_blobs, id)
        },
      )
    },
  )

  // 6. Image Card Photo Wall & Limit / BeforeUpload
  let wall_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="wall-1",
        name="kaguya-dark.jpeg",
        size_bytes=512000L,
        progress=1.0,
        status=@ui_widgets.UploadFileStatus::Done,
      ),
      @ui_widgets.UploadFileItem::new(
        id="wall-2",
        name="kaguya-light.jpeg",
        size_bytes=488000L,
        progress=1.0,
        status=@ui_widgets.UploadFileStatus::Done,
      ),
    ],
  )
  let wall_code =
    #|@ui_widgets.upload(
    #|  wall_files,
    #|  list_type=@ui_widgets.UploadListType::ImageCard,
    #|  max_files=4,
    #|  accept_extensions=[".png", ".jpg", ".jpeg"],
    #|  on_before_upload=fn(path, _sz) { true },
    #|  on_preview=fn(it) { ... },
    #|)
  let wall_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "照片墙、数量限制与校验 (ImageCard)", "Photo Wall & File Limits (ImageCard)",
    ),
    description=ci_pick(
      zh, "对齐 Naive UI `image-card-style` 与 `before-upload`：内置 96×96 虚线 `+` 上传卡、悬停预览/删除蒙层、最大数量限制 (`max_files=4`) 与扩展名校验。",
      "Naive UI `image-card-style` & `before-upload` parity: inline 96×96 dashed `+` card, hover preview/remove scrim, `max_files=4`, and extension validation.",
    ),
    code=wall_code,
    test_id="demo-upload-wall",
    fn() {
      @ui_widgets.upload(
        wall_files,
        list_type=@ui_widgets.UploadListType::ImageCard,
        max_files=4,
        accept_extensions=[".png", ".jpg", ".jpeg", ".webp"],
        on_pick=fn() {
          ci_pick_real_files_dialog(
            ctx,
            title=ci_pick(
              ctx.is_zh_peek(),
              "选择图片加入照片墙",
              "Pick Images for Photo Wall",
            ),
            wall_files,
            file_blobs,
            upload_seq,
          )
        },
        on_preview=fn(it) {
          ctx.message(
            ci_pick(
              ctx.is_zh_peek(),
              "预览图片：\{it.name}",
              "Preview image: \{it.name}",
            ),
            variant=@ui_widgets.ToastVariant::Info,
          )
        },
        on_remove=fn(id) { ci_remove_upload_item(wall_files, file_blobs, id) },
        test_id="upload-wall-widget",
      )
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="upload, upload_dropzone & UploadFileItem API",
    [
      (
        "files",
        "Signal[Array[UploadFileItem]]",
        "-",
        ci_pick(
          zh, "受控上传文件列表信号", "Controlled upload file list signal",
        ),
      ),
      (
        "trigger_mode",
        "UploadTriggerMode",
        "Button(\"Upload\")",
        ci_pick(
          zh, "触发形态：Button(label) 按钮模式或 Dragger 虚线拖拽区模式",
          "Trigger style: Button(label) or dashed Dragger drop area",
        ),
      ),
      (
        "dragger_title / dragger_subtitle",
        "String",
        "\"\"",
        ci_pick(
          zh, "Dragger 模式下的主提示标题与辅助说明文案", "Primary title and helper subtitle shown in Dragger mode",
        ),
      ),
      (
        "default_upload / submit_label",
        "Bool / String",
        "true / \"Upload\"",
        ci_pick(
          zh, "false 时显示手动提交按钮并由 on_submit 触发上传", "When false, shows a manual submit button wired to on_submit",
        ),
      ),
      (
        "show_file_list / show_download_button / show_remove_button",
        "Bool",
        "true / false / true",
        ci_pick(
          zh, "控制下方文件列表、下载按钮与移除按钮的显示",
          "Toggle visibility of file list, download button, and remove button",
        ),
      ),
      (
        "max_files / disabled",
        "Int32? / Bool",
        "None / false",
        ci_pick(
          zh, "限制最大文件数量或禁用上传交互", "Optional maximum file count limit or disabled state",
        ),
      ),
      (
        "on_pick / on_submit / on_download / on_remove / on_drop_paths",
        "Callbacks",
        "no-op",
        ci_pick(
          zh, "点击选文件、手动提交、下载保存、移除单项与拖入本地路径回调",
          "Callbacks for file pick, manual submit, download/save, item removal, and dropped paths",
        ),
      ),
      (
        "UploadFileItem::new",
        "(id~, name~, size_bytes?, progress?, status?, error_msg?, path?, url?)",
        "Pending",
        ci_pick(
          zh, "上传文件描述结构体（状态：Pending | Uploading | Done | Error）",
          "Upload item model with status: Pending | Uploading | Done | Error",
        ),
      ),
      (
        "upload_dropzone",
        "(Signal[Array[UploadFileItem]], title?, subtitle?, ...)",
        "-",
        ci_pick(
          zh, "拖拽上传区的便捷封装入口", "Convenience wrapper for dragger-mode uploads",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "上传 Upload", "Upload"),
        subtitle=ci_pick(
          zh, "Naive UI 风格文件上传组件，深度接入原生操作系统文件拖放（Windows 资源管理器 / macOS Finder / Linux 文件管理器）与 @platform_shell 文件打开/保存对话框及磁盘读写能力。",
          "Naive UI-style file upload component wired to real OS drag-and-drop (Windows Explorer / macOS Finder / Linux file managers) and @platform_shell native open/save dialogs with disk I/O.",
        ),
        badge="ui_widgets + platform_shell",
        test_id="page-header-upload",
      ),
      @chrome.demo_grid([
        basic_card, dragger_card, manual_card, controlled_card, download_card, wall_card,
      ]),
      api,
    ],
    test_id="page-comp-upload",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础用法", "Basic Button Upload")),
    ("dragger", ci_pick(zh, "拖拽上传", "Dragger Panel")),
    ("manual", ci_pick(zh, "非受控手动提交", "Manual Submit")),
    ("controlled", ci_pick(zh, "受控的文件列表", "Controlled File List")),
    ("download", ci_pick(zh, "下载文件", "Download & Save")),
    ("api", "API"),
  ]
  (page, toc)
}
