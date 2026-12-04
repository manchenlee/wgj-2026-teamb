# English localization standard — exhibition text

Applies to all **380** entries in the four approved CSVs. The six PNGs with baked Chinese are excluded. Use contemporary American English and concise, natural phrasing; keep the source's humor, discomfort, erotic tension, and consent distinctions. Translate display text only. Preserve IDs, `{safe_word}`, rich-text tags, choice effects, order, and non-text fields. The active dialogue is shared across presentation bands; the source does not identify separate Phase 1 and Phase 2 dialogue scripts.

## Glossary

| Source | English standard | Context |
| --- | --- | --- |
| 主角 / 小提琴 / 小提琴？ | You / Violin / Violin? | Speaker labels; retain the opening's uncertainty. In prose, use “the violin” when it means the instrument/person. |
| 主人 | owner | The violin's wary form of address; “master” adds a connotation the source does not always require. |
| 共鳴小提琴 | Resonance Violin | Capitalize when referring to the named instrument type. |
| 調音 / 調音模式 | tuning / Tuning Mode | Physical rhythm play and the story's double meaning. For buttons, “Start Tuning.” |
| 對話 / 對話模式 | dialogue / Dialogue Mode | Choice-based interaction. |
| 生心理切換 | Switch Modes | Tutorial heading for the Q toggle; the modes are Tuning and Dialogue. |
| 快感度 / 親密度 | Pleasure / Intimacy | Physical and emotional scores. Both decay; the tutorial must explain how each rises or falls. |
| 分數條 | Status Bars | Tutorial heading. |
| 音符；click / slide / 👆 | notes; click / slide / hold-and-rub | Preserve each distinct input action; keep the finger symbol where it appears in source. |
| 安全詞 / 紅色 | safe word / red | Preserve `{safe_word}` exactly. “Red” is the editable default/example; keep its occurrences consistent if localized. |
| 最多 10 字 | 10 characters max | Safety word validation; do not imply a longer input is accepted. |
| 音樂發表會 | recital | The player's imminent performance. |
| 演奏 / 合奏 / 合音 | play or perform / duet / harmony | Use by context. Preserve quotation marks around `合音` where present. |
| 琴弦 / 音色 | strings / tone | Keep the violin imagery in narration and endings. |
| 調教 | train | Deliberately more controlling than “tune”; retain the uneasy erotic implication. **Review:** “discipline” may better fit the intended tone in some lines. |
| 結局一–五 | Ending 1–5 | The five ending headings; keep their numbering and order. |
| 觸動心弦 | Heartstrings | Provisional English game title; the excluded logo remains Chinese. |

## Character voice

| Voice | English guidance |
| --- | --- |
| **Player / 主角** | Casual, reactive, and often flustered in the opening; short starts, self-corrections, and plain questions fit. The recital motivates them. During choices, the voice branches: caring options ask, notice discomfort, or stop; harmful options dismiss boundaries or press on. Do not make every line uniformly kind, competent, or predatory. In endings, follow the branch's actual behavior. Avoid therapy jargon and polished speeches. |
| **Violin / 小提琴** | Blunt and guarded, with clipped challenges and reluctant pauses. He expects the new owner to repeat earlier coercion, so his early skepticism should remain sharp. His reactions vary by choice: embarrassment, pleasure, irritation, pain, and distrust are all present. In the success ending, vulnerability comes through without a sudden personality change; in the ignored safe word ending, his command to stop is unmistakable. Avoid making him uniformly coy, submissive, or archaic. |
| **Narration and messages** | Unattributed lines are narration or displayed messages, not another speaking character. Keep the source's point of view and occasional awkward humor. The seller's message can sound politely commercial; narration should stay direct and vivid. Do not add moral commentary or soften harm in failure endings. |

Progression is evidenced by opening → safety word agreement → shared gameplay feedback → branch-specific endings. The game has one logical `phase_1` configuration and five visual presentation bands; do not invent a fixed Phase 2 voice change.

## Representative samples

Line breaks below are shown with `<br>` for review; the translated JSON should contain normal newline characters where needed. `【...】`, `{safe_word}`, and color tags are preserved where they carry display or runtime meaning.

| Stable ID | Chinese source | Proposed English | Decision, if needed |
| --- | --- | --- | --- |
| `opening.r15.text` | 「尊敬的貴客，您的共鳴小提琴已抵達，<br>期待您與他共譜一曲專屬你們的『合音』。」 | “Dear customer, your Resonance Violin has arrived.<br>We hope the two of you make a ‘harmony’ all your own.” | Keep the source's quotation marks around “harmony.” |
| `opening.r18.text` | 這裡是……原來如此，你就是我的新主人吧。<br>幹嘛這張臉？第一次見到小提琴嗎？ | So this is... I see. You're my new owner.<br>What's with that look? Never seen a violin before? | Dry challenge, not formal deference. |
| `opening.r51.text` | ……真正興致上來的時候，不管說什麼你都停不下來，<br>設置這個……沒有意義。 | ...Once you really get into it, you won't stop, no matter what I say.<br>There's no point setting a safe word. | His mistrust is explicit. |
| `opening.r66.text` | （雖然不知道接下來的相處中，能不能讓眼前的男人稍稍放下心防，<br>但無論如何，為了我的音樂發表會，我都要「調教」你！） | (I don't know if he'll let his guard down around me.<br>But for my recital, I'm going to “train” you!) | Keep the player's jarring self-justification; review `調教` tone. |
| `ui.TitleScreen.StartButtonRoot/ButtonLabel.text` | 遊戲開始 | Start Game | Short button text. |
| `tutorial.step.0.heading` | 生心理切換 | Switch Modes | Describes the Q toggle, not a psychology setting. |
| `tutorial.step.1.body` | 請在圓圈縮小時操作三種音符：<br>[color=#dc313b]紅色「click」[/color]：單次點擊。<br>[color=#347db4]藍色「slide」[/color]：按住並沿軌跡滑動。<br>[color=#d88a00]黃色「👆」[/color]：在圓形內按住，轉圈或左右滑動。 | Hit the three note types as the circle shrinks:<br>[color=#dc313b]Red “click”[/color]: Click once.<br>[color=#347db4]Blue “slide”[/color]: Hold and follow the path.<br>[color=#d88a00]Yellow “👆”[/color]: Hold inside the circle, then move in circles or side to side. | Keep the three actions distinct and tags intact. |
| `tutorial.step.3.body` | [color=#1766b1]快感度[/color]：調音模式中，正確操作會加分，反之扣分。<br>[color=#be2537]親密度[/color]：對話模式中，選擇合適回覆會加分，反之扣分。<br>兩者皆會隨時間減少，請時刻觀察小提琴的狀態，適時切換模式。<br>任一過低或過高都會進入不同結局。<br>試著調整分數，解開所有結局吧！ | [color=#1766b1]Pleasure[/color]: Hit notes correctly in Tuning Mode to raise it. Mistakes lower it.<br>[color=#be2537]Intimacy[/color]: Choose fitting replies in Dialogue Mode to raise it. Poor choices lower it.<br>Both decrease over time. Watch the violin and switch modes as needed.<br>If either score gets too low or too high, you'll reach a different ending.<br>Adjust both scores to discover every ending! | Preserve score rules despite mixed-language image labels. |
| `ui.WarningScreen.BodyLabel.text` | 本作含成人及 BDSM 內容，<br>僅供 18 歲以上玩家。<br>未達法定年齡請立即離開。 | This game contains adult and BDSM content.<br>For players 18 and over only.<br>If you're under the legal age, please leave now. | Keep the age restriction direct. |
| `feedback.psychological_dialogue_01.choice.option_2` | ……你不說話，是希望我用猜的嗎？ | ...If you won't tell me, am I supposed to guess? | Positive choice asks him to communicate. |
| `feedback.psychological_dialogue_02.feedback.0` | ……唔……！呃……{safe_word}……不，沒什麼。 | ...Ngh...! Uh... {safe_word}... No, it's nothing. | His attempted retraction does not cancel the safe word. |
| `feedback.psychological_dialogue_02.choice.option_1` | 【繼續調教。】 | 【Keep training him.】 | Harmful choice; triggers ending V. |
| `feedback.psychological_dialogue_02.choice.option_2` | 【乖乖停下動作。】 | 【Stop immediately.】 | Respectful choice; action must be clear. |
| `feedback.psychological_dialogue_05.feedback.5` | 哈……哈……夠了啦。<br>【他喘著氣，略帶埋怨地看著你。】 | Ha... ha... That's enough.<br>【He catches his breath and gives you a reproachful look.】 | A boundary beneath the teasing. |
| `feedback.psychological_dialogue_08.choice.option_2` | 我說，我可以碰你脖子嗎？ | Hey, can I touch your neck? | Asking permission is the positive choice. |
| `feedback.psychological_dialogue_10.choice.option_1` | 小提琴不都有兩個孔，讓我物盡其用嘛。 | Doesn't a violin have two holes? Let me put them both to use. | Objectifying joke; preserve its negative effect and sexual implication. |
| `ending.peak_depletion_failure.step.5` | ……罷了，至少你有停下來，不是逼我繼續。 | ...Forget it. At least you stopped. You didn't force me to keep going. | Faint credit, not reconciliation. |
| `ending.physical_imbalance_failure.step.8` | 剛剛的聲音，比其合奏，更像是哀號……<br>這真的是舒服的嗎？還是說，其實他不想要這樣的感覺？ | What you just heard sounded more like a cry of pain than a duet...<br>Did that really feel good to him? Or did he not want that feeling? | `比其` appears to be a typo for `比起`; review if meaning differs. |
| `ending.success.step.8` | 他抽噎了幾聲，隨後像是想起你還在場，<br>立刻拉了旁邊的枕頭遮住自己的臉。<br>即便如此，也能聽到枕頭下依稀的聲響…… | He sniffles, then seems to remember you're still there.<br>He grabs a pillow and hides his face behind it.<br>Even so, you can hear faint sounds from underneath... | Keep the vulnerability understated; source does not specify a voice. |
| `ending.safeword_ignored_failure.step.0` | ……住手！{safe_word}、{safe_word}……！ | ...Stop! {safe_word}, {safe_word}...! | Urgent command; preserve both placeholders. |

**Human review needed:** confirm the erotic strength of `調教` (“train” versus “discipline”). The suspected `比其` typo does not affect the proposed meaning unless the author intended another reading.
