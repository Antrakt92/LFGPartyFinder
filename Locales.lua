local _, addon = ...

local translations = { enUS = {} }
local codes = { "deDE", "frFR", "itIT", "esES", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }
for _, code in ipairs(codes) do translations[code] = {} end
translations.esMX = translations.esES
addon.translations = translations

local function add(rows)
    for row in rows:gmatch("[^\r\n]+") do
        local key, values = row:match("^([^|]+)|(.+)$")
        local column = 0
        for value in values:gmatch("[^|]+") do
            column = column + 1
            translations[codes[column]][key] = value
        end
        assert(column == #codes, key)
    end
end

add([=[
New listing|Neuer Eintrag|Nouvelle annonce|Nuovo annuncio|Nuevo anuncio|Novo anúncio|Новое объявление|새 등록|新登记|新登記
New match sound|Ton bei Treffern|Son des résultats|Suono nuovi risultati|Sonido de resultados|Som de resultados|Звук новых результатов|새 결과 알림음|新结果提示音|新結果提示音
Play once for new matches on this tab after a refresh.|Ein Ton bei neuen Treffern im aktuellen Tab nach dem Aktualisieren.|Un son si de nouveaux résultats apparaissent dans cet onglet après actualisation.|Un suono per i nuovi risultati di questa scheda dopo un aggiornamento.|Suena una vez al actualizar si hay nuevos resultados en esta pestaña.|Toca uma vez se houver novos resultados nesta aba ao atualizar.|Один сигнал, если после обновления на открытой вкладке появились новые совпадения.|새로 고침 후 이 탭에 새 결과가 있으면 한 번 울립니다.|刷新后当前标签页有新匹配时响一次。|重新整理後目前頁籤有新配對時響一次。
All styles|Alle Spielstile|Tous les styles|Tutti gli stili|Todos los estilos|Todos os estilos|Все стили|모든 스타일|所有风格|所有風格
Open roles unknown|Offene Rollen unbekannt|Rôles libres inconnus|Ruoli disponibili sconosciuti|Roles libres desconocidos|Vagas desconhecidas|Свободные роли неизвестны|빈 역할을 알 수 없음|空缺职责未知|空缺角色未知
Hide until reload|Bis zum Neuladen ausblenden|Masquer jusqu’au rechargement|Nascondi fino alla ricarica|Ocultar hasta recargar|Ocultar até recarregar|Скрыть до перезагрузки интерфейса|UI 재시작까지 숨기기|隐藏至重载界面|隱藏至重載介面
Show hidden listings|Ausgeblendete Einträge anzeigen|Afficher les annonces masquées|Mostra annunci nascosti|Mostrar anuncios ocultos|Mostrar anúncios ocultos|Показать скрытые объявления|숨긴 목록 표시|显示隐藏的登记|顯示隱藏的登記
Last action: %s (%s ago)|Letzte Aktion: %s (vor %s)|Dernière action : %s (il y a %s)|Ultima azione: %s (%s fa)|Última acción: %s (hace %s)|Última ação: %s (há %s)|Последнее действие: %s (%s назад)|최근 동작: %s (%s 전)|上次操作：%s（%s前）|上次操作：%s（%s前）
Please wait two seconds between actions.|Bitte zwei Sekunden zwischen Aktionen warten.|Attendez deux secondes entre les actions.|Attendi due secondi tra le azioni.|Espera dos segundos entre acciones.|Aguarde dois segundos entre as ações.|Между действиями нужно подождать две секунды.|동작 사이에 2초간 기다리세요.|请在两次操作之间等待两秒。|請在兩次操作之間等待兩秒。
Missing|Fehlt|Manque|Manca|Faltan|Faltam|Нужны|부족|缺少|缺少
Missing roles|Fehlende Rollen|Rôles manquants|Ruoli mancanti|Roles que faltan|Funções em falta|Недостающие роли|부족한 역할|缺少的职责|缺少的角色
Only show players for gray slots. Paused when party roles are unknown.|Nur Spieler für graue Plätze anzeigen. Pausiert bei unbekannten Rollen.|Afficher les joueurs pour les places grises. Filtre suspendu si les rôles sont inconnus.|Mostra solo giocatori per i posti grigi. Filtro sospeso se i ruoli non sono noti.|Solo jugadores para huecos grises. Se pausa si se desconocen los roles.|Só jogadores para vagas em cinza. Pausa se as funções forem desconhecidas.|Показывать только игроков на серые места. Если роли группы неизвестны, фильтр приостановлен.|회색 칸에 맞는 플레이어만 표시합니다. 파티 역할을 알 수 없으면 필터가 일시 중지됩니다.|仅显示符合灰色空位的玩家。队伍职责未知时暂停筛选。|僅顯示符合灰色空位的玩家。隊伍角色未知時暫停篩選。
Hey! Invited you for %dungeon%. %party% %needed%|Hi! Einladung für %dungeon%. %party% %needed%|Salut ! Je t’ai invité pour %dungeon%. %party% %needed%|Ciao! Ti ho invitato per %dungeon%. %party% %needed%|¡Hola! Te invité para %dungeon%. %party% %needed%|Oi! Convidei você para %dungeon%. %party% %needed%|Привет! Приглашаю в %dungeon%. %party% %needed%|안녕하세요! %dungeon%에 초대했어요. %party% %needed%|你好！邀请你参加 %dungeon%。%party% %needed%|你好！邀請你參加 %dungeon%。%party% %needed%
Hey! Got room for a level %level% %talents% %class%?|Hi! Noch Platz für %talents% %class% auf Stufe %level%?|Salut ! Une place pour %talents% %class% niveau %level% ?|Ciao! C’è posto per %talents% %class% di livello %level%?|¡Hola! ¿Hay sitio para %talents% %class% de nivel %level%?|Oi! Tem vaga para %talents% %class% de nível %level%?|Привет! Есть место для %talents% %class% %level%-го уровня?|안녕하세요! %level% 레벨 %talents% %class% 자리 있나요?|你好！还有 %level% 级 %talents% %class% 的位置吗？|你好！還有 %level% 級 %talents% %class% 的位置嗎？
I'm %s.|Ich bin %s.|Je suis %s.|Sono %s.|Soy %s.|Sou %s.|Я %s.|저는 %s입니다.|我是%s。|我是%s。
We have %s.|Wir haben %s.|Nous avons %s.|Abbiamo %s.|Tenemos %s.|Temos %s.|У нас %s.|지금 %s 있어요.|我们已有%s。|我們已有%s。
Need %s.|Gesucht: %s.|On cherche : %s.|Cerchiamo: %s.|Buscamos: %s.|Procuramos: %s.|Нужны: %s.|필요한 역할: %s.|还缺%s。|還缺%s。
a tank|einen Tank|un tank|un difensore|un tanque|um tanque|танк|방어 1명|一名坦克|一名坦克
a healer|einen Heiler|un soigneur|un guaritore|un sanador|um curador|лекарь|치유 1명|一名治疗|一名治療
%d DPS|%d DD|%d DPS|%d assaltatori|%d DPS|%d DPS|бойцов: %d|공격 %d명|%d 名输出|%d 名輸出
%d spot left.|%d Platz frei.|%d place libre.|%d posto libero.|Queda %d plaza.|Resta %d vaga.|Свободно мест: %d.|빈자리 %d개.|还剩 %d 个位置。|還剩 %d 個位置。
%d spots left.|%d Plätze frei.|%d places libres.|%d posti liberi.|Quedan %d plazas.|Restam %d vagas.|Свободно мест: %d.|빈자리 %d개.|还剩 %d 个位置。|還剩 %d 個位置。
]=])

add([=[
Players|Spieler|Joueurs|Giocatori|Jugadores|Jogadores|Игроки|플레이어|玩家|玩家
Groups|Gruppen|Groupes|Gruppi|Grupos|Grupos|Группы|파티|队伍|隊伍
Settings|Einstellungen|Paramètres|Impostazioni|Ajustes|Configurações|Настройки|설정|设置|設定
Search|Suchen|Rechercher|Cerca|Buscar|Buscar|Поиск|검색|搜索|搜尋
Choose dungeons|Dungeons wählen|Choisir des donjons|Scegli spedizioni|Elegir mazmorras|Escolher masmorras|Выбрать подземелья|던전 선택|选择地下城|選擇地城
Find roles|Rollen|Rôles ciblés|Cerca ruoli|Buscar rol|Buscar função|Ищу роли|찾는 역할|查找职责|搜尋職責
Has roles|Besetzt|Déjà là|Già presenti|Ya tiene|Já tem|Есть роли|포함 역할|已有职责|已有職責
My roles|Meine Rollen|Mes rôles|I miei ruoli|Mis roles|Minhas funções|Мои роли|내 역할|我的职责|我的職責
List Me|Eintragen|M’inscrire|Iscrivimi|Anotarme|Inscrever-me|В список|등록|登记自己|登記自己
List Party|Gruppe melden|Inscrire groupe|Iscrivi gruppo|Anotar grupo|Inscrever grupo|Записать группу|파티 등록|登记队伍|登記隊伍
Listed|Eingetragen|Inscrit|Iscritto|Anotado|Inscrito|В списке|등록됨|已登记|已登記
Listing…|Eintragen…|Inscription…|Iscrizione…|Anotando…|Inscrevendo…|Запись…|등록 중…|登记中…|登記中…
Unlist|Austragen|Retirer|Rimuovi|Retirar|Retirar|Снять|등록 취소|取消登记|取消登記
Unlisting…|Austragen…|Retrait…|Rimozione…|Retirando…|Retirando…|Снятие…|취소 중…|取消中…|取消中…
Fits me|Passt|Place libre|Posto per me|Hay sitio|Tem vaga|Есть место|내 자리 있음|有我的位置|有我的位置
Nearby only|Nur in Nähe|À proximité|Solo vicini|Solo cerca|Só próximos|Только рядом|근처만|只看附近|只看附近
%d nearby|%d in der Nähe|À proximité : %d|Nelle vicinanze: %d|Cerca: %d|Próximos: %d|Рядом: %d|근처 %d명|附近 %d 人|附近 %d 人
Search languages|Suchsprachen|Langues LFG|Lingue LFG|Idiomas LFG|Idiomas LFG|Языки поиска|검색 언어|搜索语言|搜尋語言
All languages|Alle Sprachen|Toutes les langues|Tutte le lingue|Todos los idiomas|Todos os idiomas|Все языки|모든 언어|所有语言|所有語言
%d selected|%d ausgewählt|Sélection : %d|Selezionate: %d|Selección: %d|Selecionados: %d|Выбрано: %d|%d개 선택|已选 %d 项|已選 %d 項
Interface language|Oberflächensprache|Langue de l’interface|Lingua dell’interfaccia|Idioma de la interfaz|Idioma da interface|Язык интерфейса|인터페이스 언어|界面语言|介面語言
Game language|Spielsprache|Langue du jeu|Lingua del gioco|Idioma del juego|Idioma do jogo|Язык игры|게임 언어|游戏语言|遊戲語言
Font|Schriftart|Police|Carattere|Fuente|Fonte|Шрифт|글꼴|字体|字型
Automatic|Automatisch|Automatique|Automatico|Automático|Automática|Автоматически|자동|自动|自動
Font preview|Schriftvorschau|Aperçu de la police|Anteprima carattere|Vista previa|Prévia da fonte|Образец шрифта|글꼴 미리보기|字体预览|字型預覽
Install or enable Antrakt Fonts for more choices.|Für weitere Schriften Antrakt Fonts installieren oder aktivieren.|Installez ou activez Antrakt Fonts pour plus de choix.|Installa o attiva Antrakt Fonts per altre opzioni.|Instala o activa Antrakt Fonts para ver más opciones.|Instale ou ative Antrakt Fonts para ver mais opções.|Установите или включите Antrakt Fonts, чтобы выбрать другие шрифты.|더 많은 글꼴을 보려면 Antrakt Fonts를 설치하거나 활성화하세요.|安装或启用 Antrakt Fonts 以使用更多字体。|安裝或啟用 Antrakt Fonts 以使用更多字型。
Tank|Tank|Tank|Difensore|Tanque|Tanque|Танк|방어|坦克|坦克
Healer|Heiler|Soigneur|Guaritore|Sanador|Curador|Лекарь|치유|治疗|治療
Damage|Schaden|Dégâts|Assaltatore|Daño|Dano|Боец|공격|伤害输出|傷害輸出
Unknown|Unbekannt|Inconnu|Sconosciuto|Desconocido|Desconhecido|Неизвестно|알 수 없음|未知|未知
Unknown dungeon|Unbekannter Dungeon|Donjon inconnu|Spedizione sconosciuta|Mazmorra desconocida|Masmorra desconhecida|Подземелье неизвестно|알 수 없는 던전|未知地下城|未知地城
Unknown zone|Unbekanntes Gebiet|Zone inconnue|Zona sconosciuta|Zona desconocida|Área desconhecida|Зона неизвестна|알 수 없는 지역|未知区域|未知區域
Role unknown|Unbekannte Rolle|Rôle inconnu|Ruolo sconosciuto|Rol desconocido|Função desconhecida|Роль неизвестна|알 수 없는 역할|未知职责|未知職責
Dungeon: %s|Dungeon: %s|Donjon : %s|Spedizione: %s|Mazmorra: %s|Masmorra: %s|Подземелье: %s|던전: %s|地下城：%s|地城：%s
Dungeons: %s|Dungeons: %s|Donjons : %s|Spedizioni: %s|Mazmorras: %s|Masmorras: %s|Подземелья: %s|던전: %s|地下城：%s|地城：%s
Zone: %s|Gebiet: %s|Zone : %s|Zona: %s|Zona: %s|Área: %s|Зона: %s|지역: %s|区域：%s|區域：%s
Leader zone: %s|Gebiet der Leitung: %s|Zone du chef : %s|Zona del capo: %s|Zona del líder: %s|Área do líder: %s|Зона лидера: %s|파티장 지역: %s|队长所在区域：%s|隊長所在區域：%s
Leader: %s|Leitung: %s|Chef : %s|Capo: %s|Líder: %s|Líder: %s|Лидер: %s|파티장: %s|队长：%s|隊長：%s
%s (leader)|%s (Leitung)|%s (chef)|%s (capo)|%s (líder)|%s (líder)|%s (лидер)|%s (파티장)|%s（队长）|%s（隊長）
%s (nearby)|%s (in der Nähe)|%s (à proximité)|%s (vicino)|%s (cerca)|%s (próximo)|%s (рядом)|%s (근처)|%s（附近）|%s（附近）
Comment: %s|Kommentar: %s|Commentaire : %s|Commento: %s|Comentario: %s|Comentário: %s|Комментарий: %s|메모: %s|备注：%s|備註：%s
Level %d|Stufe %d|Niveau %d|Livello %d|Nivel %d|Nível %d|Уровень %d|%d 레벨|%d 级|%d 級
%d players|%d Spieler|%d joueurs|%d giocatori|%d jugadores|%d jogadores|Игроков: %d|플레이어 %d명|%d 名玩家|%d 名玩家
%d player found|%d Spieler gefunden|%d joueur trouvé|%d giocatore trovato|%d jugador encontrado|%d jogador encontrado|Найден игрок: %d|플레이어 %d명 찾음|找到 %d 名玩家|找到 %d 名玩家
%d players found|%d Spieler gefunden|%d joueurs trouvés|%d giocatori trovati|%d jugadores encontrados|%d jogadores encontrados|Игроков найдено: %d|플레이어 %d명 찾음|找到 %d 名玩家|找到 %d 名玩家
%d group|%d Gruppe|%d groupe|%d gruppo|%d grupo|%d grupo|Группа: %d|파티 %d개|%d 支队伍|%d 支隊伍
%d groups|%d Gruppen|%d groupes|%d gruppi|%d grupos|%d grupos|Групп: %d|파티 %d개|%d 支队伍|%d 支隊伍
+%d more|+%d weitere|+%d autres|Altri %d|+%d más|+%d a mais|Ещё %d|외 %d명|另有 %d 人|另有 %d 人
Updated %s ago|Vor %s aktualisiert|Mis à jour il y a %s|Aggiornato %s fa|Actualizado hace %s|Atualizado há %s|Обновлено %s назад|%s 전 갱신|%s前更新|%s前更新
%ds|%d s|%d s|%d s|%d s|%d s|%d с|%d초|%d秒|%d秒
%dm|%d min|%d min|%d min|%d min|%d min|%d мин|%d분|%d分钟|%d分鐘
%dh|%d Std.|%d h|%d h|%d h|%d h|%d ч|%d시간|%d小时|%d小時
]=])

add([=[
Reset|Zurücksetzen|Réinitialiser|Ripristina|Restablecer|Redefinir|Сбросить|초기화|重置|重設
Reset filters|Filter zurücksetzen|Effacer filtres|Azzera filtri|Quitar filtros|Limpar filtros|Сбросить фильтры|필터 초기화|重置筛选|重設篩選
Automatically select the first recommended dungeon|Ersten empfohlenen Dungeon automatisch wählen|Choisir automatiquement le premier donjon recommandé|Seleziona automaticamente la prima spedizione consigliata|Seleccionar automáticamente la primera mazmorra recomendada|Selecionar automaticamente a primeira masmorra recomendada|Автоматически выбирать первое рекомендованное подземелье|첫 번째 추천 던전 자동 선택|自动选择首个推荐地下城|自動選擇首個推薦地城
Uses the first dungeon recommended for your level.|Wählt den ersten Dungeon für deine Stufe.|Choisit le premier donjon recommandé pour votre niveau.|Sceglie la prima spedizione consigliata per il tuo livello.|Elige la primera mazmorra recomendada para tu nivel.|Escolhe a primeira masmorra recomendada para seu nível.|Выбирает первое подземелье, рекомендованное для вашего уровня.|현재 레벨에 맞는 첫 추천 던전을 선택합니다.|选择适合你等级的首个推荐地下城。|選擇適合你等級的首個推薦地城。
When off, only your manually picked dungeons stay selected.|Ausgeschaltet bleiben nur manuell gewählte Dungeons ausgewählt.|Si désactivé, seuls les donjons choisis manuellement restent cochés.|Se disattivata, restano selezionate solo le spedizioni scelte a mano.|Al desactivarlo, solo quedan las mazmorras elegidas a mano.|Desativado, mantém apenas as masmorras escolhidas manualmente.|Если выключено, сохраняется только ручной выбор.|끄면 직접 고른 던전만 선택됩니다.|关闭后只保留手动选择的地下城。|關閉後只保留手動選擇的地城。
Whisper on invite|Beim Einladen flüstern|Chuchoter à l’invitation|Sussurra all’invito|Susurrar al invitar|Sussurrar ao convidar|Шепнуть при приглашении|초대 시 귓속말|邀请时密语|邀請時密語
Send the message when you click + on a player.|Sendet beim Klick auf + eine Nachricht an den Spieler.|Envoie un message en cliquant sur + sur un joueur.|Invia il messaggio al giocatore quando premi +.|Envía el mensaje al pulsar + sobre un jugador.|Envia a mensagem ao clicar em + em um jogador.|Отправляет сообщение при нажатии + на карточке игрока.|플레이어의 +를 누르면 메시지를 보냅니다.|点击玩家卡片上的 + 时发送消息。|點擊玩家卡片上的 + 時傳送訊息。
Invite message|Einladungsnachricht|Message d’invitation|Messaggio d’invito|Mensaje de invitación|Mensagem de convite|Сообщение при приглашении|초대 메시지|邀请消息|邀請訊息
Ask to join message|Beitrittsnachricht|Message de candidature|Messaggio di richiesta|Mensaje para pedir sitio|Mensagem para pedir vaga|Сообщение при запросе в группу|참가 요청 메시지|入队请求消息|入隊請求訊息
Listing comment|Eintragskommentar|Commentaire d’annonce|Commento dell’annuncio|Comentario del anuncio|Comentário do anúncio|Комментарий объявления|등록 메모|登记备注|登記備註
Saved listing comment|Gespeicherter Kommentar|Commentaire enregistré|Commento salvato|Comentario guardado|Comentário salvo|Сохранённый комментарий|저장된 등록 메모|已保存的备注|已儲存的備註
Open Blizzard form|Blizzard-Formular|Formulaire Blizzard|Modulo Blizzard|Formulario de Blizzard|Formulário Blizzard|Форма Blizzard|블리자드 양식 열기|打开暴雪表单|開啟暴雪表單
Open comment field|Kommentarfeld öffnen|Ouvrir le commentaire|Apri commento|Abrir comentario|Abrir comentário|Открыть поле комментария|메모 입력란 열기|打开备注栏|開啟備註欄
Listing options|Eintragsoptionen|Options d’annonce|Opzioni annuncio|Opciones del anuncio|Opções do anúncio|Параметры объявления|등록 옵션|登记选项|登記選項
Playstyle|Spielstil|Style de jeu|Stile di gioco|Estilo de juego|Estilo de jogo|Стиль игры|플레이 방식|游戏风格|遊戲風格
Learning|Lernen|Apprentissage|Apprendimento|Aprendizaje|Aprendizado|Обучение|학습|学习|學習
Relaxed|Entspannt|Détendu|Rilassato|Relajado|Descontraído|Спокойный|편안함|休闲|休閒
Competitive|Wettbewerbsorientiert|Compétitif|Competitivo|Competitivo|Competitivo|Соревновательный|경쟁|竞技|競技
Expert|Experte|Expert|Esperto|Experto|Especialista|Эксперт|숙련|专家|專家
Voice chat|Sprachchat|Discussion vocale|Chat vocale|Chat de voz|Conversa por voz|Голосовой чат|음성 대화|语音聊天|語音聊天
None|Keiner|Aucun|Nessuna|Ninguno|Nenhuma|Нет|없음|无|無
In-game|Im Spiel|En jeu|Nel gioco|En el juego|No jogo|В игре|게임 내|游戏内|遊戲內
Custom|Benutzerdefiniert|Personnalisé|Personalizzato|Personalizado|Personalizado|Свой вариант|사용자 지정|自定义|自訂
Comment…|Kommentar…|Commentaire…|Commento…|Comentario…|Comentário…|Комментарий…|메모…|备注…|備註…
New Player Friendly|Anfängerfreundlich|Débutants bienvenus|Adatto ai principianti|Apto para principiantes|Iniciantes bem-vindos|Для новичков|초보자 환영|欢迎新手|歡迎新手
Welcome players who are new to the dungeon.|Spieler ohne Dungeon-Erfahrung sind willkommen.|Les joueurs qui découvrent le donjon sont les bienvenus.|Accetta giocatori alla prima esperienza in questa spedizione.|Da la bienvenida a quienes aún no conocen la mazmorra.|Receba quem ainda não conhece a masmorra.|Приглашайте тех, кто ещё не знаком с подземельем.|던전이 처음인 플레이어도 환영합니다.|欢迎不熟悉该地下城的玩家。|歡迎不熟悉該地城的玩家。
Invite to Party|In Gruppe einladen|Inviter dans le groupe|Invita nel gruppo|Invitar al grupo|Convidar para o grupo|Пригласить в группу|파티 초대|邀请入队|邀請入隊
Suggest Invite|Einladung vorschlagen|Suggérer une invitation|Suggerisci invito|Sugerir invitación|Sugerir convite|Предложить приглашение|초대 제안|建议邀请|建議邀請
Request Invite|Einladung anfragen|Demander une invitation|Richiedi invito|Pedir invitación|Pedir convite|Запросить приглашение|초대 요청|请求邀请|請求邀請
Send Message|Nachricht senden|Envoyer un message|Invia messaggio|Enviar mensaje|Enviar mensagem|Написать сообщение|메시지 보내기|发送消息|傳送訊息
Send join message|Beitrittsnachricht senden|Envoyer une candidature|Invia richiesta|Enviar solicitud|Enviar pedido de vaga|Написать лидеру группы|참가 메시지 보내기|发送入队消息|傳送入隊訊息
Show all levels|Alle Stufen anzeigen|Afficher tous les niveaux|Mostra tutti i livelli|Mostrar todos los niveles|Mostrar todos os níveis|Все уровни|모든 레벨 표시|显示所有等级|顯示所有等級
No dungeons for this level|Keine Dungeons für diese Stufe|Aucun donjon à ce niveau|Nessuna spedizione per questo livello|Sin mazmorras para este nivel|Nenhuma masmorra neste nível|Нет подземелий для этого уровня|이 레벨에 맞는 던전 없음|当前等级没有地下城|目前等級沒有地城
Wait for the dungeon list to load.|Warte, bis die Dungeonliste geladen ist.|Attendez le chargement de la liste des donjons.|Attendi il caricamento delle spedizioni.|Espera a que se cargue la lista de mazmorras.|Aguarde a lista de masmorras carregar.|Дождитесь загрузки списка подземелий.|던전 목록이 로드될 때까지 기다리세요.|请等待地下城列表加载。|請等待地城清單載入。
Show %s|%s anzeigen|Afficher : %s|Mostra: %s|Mostrar: %s|Mostrar: %s|Показывать: %s|%s 표시|显示：%s|顯示：%s
Has %s|Besetzt: %s|Déjà présent : %s|Già presente: %s|Ya tiene: %s|Já tem: %s|Уже есть: %s|포함: %s|已有：%s|已有：%s
Previous classes|Vorherige Klassen|Classes précédentes|Classi precedenti|Clases anteriores|Classes anteriores|Предыдущие классы|이전 직업|上一页职业|上一頁職業
Next classes|Nächste Klassen|Classes suivantes|Classi successive|Clases siguientes|Próximas classes|Следующие классы|다음 직업|下一页职业|下一頁職業
Click to show or hide this class in Players and Groups.|Zeigt oder verbirgt diese Klasse bei Spielern und Gruppen.|Affiche ou masque cette classe dans Joueurs et Groupes.|Mostra o nasconde la classe in Giocatori e Gruppi.|Muestra u oculta la clase en Jugadores y Grupos.|Exibe ou oculta a classe em Jogadores e Grupos.|Показывает или скрывает этот класс в игроках и группах.|플레이어와 파티에서 이 직업을 표시하거나 숨깁니다.|在玩家和队伍中显示或隐藏此职业。|在玩家和隊伍中顯示或隱藏此職業。
Only show players in or near a selected dungeon.|Zeigt Spieler im oder nahe am gewählten Dungeon.|Affiche les joueurs dans le donjon choisi ou à proximité.|Mostra giocatori dentro o vicino a una spedizione scelta.|Muestra jugadores dentro o cerca de una mazmorra elegida.|Mostra jogadores em uma masmorra selecionada ou perto dela.|Показывает игроков в выбранном подземелье или рядом.|선택한 던전 안이나 근처의 플레이어만 표시합니다.|只显示在所选地下城内或附近的玩家。|只顯示在所選地城內或附近的玩家。
Shows groups with at least one of the checked roles already filled.|Zeigt Gruppen, die mindestens eine gewählte Rolle besetzt haben.|Affiche les groupes qui ont déjà au moins un des rôles cochés.|Mostra i gruppi che hanno già almeno un ruolo selezionato.|Muestra grupos con al menos un rol marcado ya cubierto.|Mostra grupos que já têm pelo menos uma das funções marcadas.|Показывает группы, где уже занята хотя бы одна из выбранных ролей.|선택한 역할 중 하나 이상이 이미 있는 파티를 표시합니다.|显示已有人担任至少一个所选职责的队伍。|顯示已有人擔任至少一個所選職責的隊伍。
Shows groups with an opening for any of your selected roles. Select at least one role to use this filter.|Zeigt Gruppen mit Platz für mindestens eine deiner gewählten Rollen.|Affiche les groupes qui ont une place pour au moins un de vos rôles.|Mostra i gruppi con un posto libero per almeno uno dei tuoi ruoli.|Muestra grupos con sitio para al menos uno de tus roles.|Mostra grupos com vaga para pelo menos uma das suas funções.|Показывает группы со свободным местом хотя бы для одной из ваших ролей.|내가 선택한 역할 중 하나 이상에 빈자리가 있는 파티를 표시합니다.|显示至少有一个所选职责空位的队伍。|顯示至少有一個所選職責空缺的隊伍。
Used by Fits me and when listing solo. While listed solo, the checked icons show your current listing roles.|Gilt für passende Gruppen und deinen Soloeintrag. Bei aktivem Soloeintrag siehst du die dort gemeldeten Rollen.|Sert à trouver une place et à s’inscrire en solo. Une fois inscrit, les rôles cochés sont ceux de l’annonce.|Usato per trovare un posto e per l’iscrizione da solista. Quando sei iscritto, mostra i ruoli dell’annuncio.|Se usa para buscar sitio y anotarte en solitario. Al anotarte, muestra los roles del anuncio.|Usado para buscar vaga e se inscrever solo. Quando inscrito, mostra as funções do anúncio.|Роли для фильтра «Есть место» и одиночной записи. После записи показаны роли объявления.|빈자리 필터와 개인 등록에 사용됩니다. 등록하면 현재 등록한 역할을 표시합니다.|用于空位筛选和单人登记。单人登记后显示当前登记的职责。|用於空缺篩選及單人登記。單人登記後顯示目前登記的職責。
]=])

add([=[
Searching…|Suche…|Recherche…|Ricerca…|Buscando…|Buscando…|Поиск…|검색 중…|搜索中…|搜尋中…
Checking for listings…|Einträge werden geprüft…|Vérification des annonces…|Verifica annunci…|Comprobando anuncios…|Verificando anúncios…|Проверка объявлений…|등록 확인 중…|正在检查登记…|正在檢查登記…
Waiting for the previous search to finish…|Warte auf die vorige Suche…|Attente de la recherche précédente…|Attendo la ricerca precedente…|Esperando la búsqueda anterior…|Aguardando a busca anterior…|Ждём завершения предыдущего поиска…|이전 검색이 끝나기를 기다리는 중…|正在等待上一次搜索完成…|正在等待上一次搜尋完成…
Selection changed. Search again.|Auswahl geändert. Suche erneut.|Sélection modifiée. Relancez la recherche.|Selezione cambiata. Cerca di nuovo.|Cambió la selección. Vuelve a buscar.|Seleção alterada. Busque novamente.|Выбор изменился. Повторите поиск.|선택이 바뀌었습니다. 다시 검색하세요.|选择已更改，请重新搜索。|選擇已變更，請重新搜尋。
Dungeon information is loading. Click Search to refresh.|Dungeondaten werden geladen. Klicke auf Suchen.|Chargement des donjons. Cliquez sur Rechercher.|Caricamento spedizioni. Premi Cerca per aggiornare.|Cargando mazmorras. Pulsa Buscar para actualizar.|Carregando masmorras. Clique em Buscar para atualizar.|Подземелья загружаются. Нажмите «Поиск», чтобы обновить.|던전 정보를 불러오는 중입니다. 검색을 눌러 새로 고치세요.|正在加载地下城信息，点击搜索刷新。|正在載入地城資訊，點擊搜尋更新。
Showing previous results. Click Search to refresh.|Vorige Ergebnisse. Klicke auf Suchen.|Résultats précédents. Cliquez sur Rechercher.|Risultati precedenti. Premi Cerca per aggiornare.|Resultados anteriores. Pulsa Buscar para actualizar.|Resultados anteriores. Clique em Buscar para atualizar.|Предыдущие результаты. Нажмите «Поиск», чтобы обновить.|이전 결과입니다. 검색을 눌러 새로 고치세요.|正在显示上次的结果，点击搜索刷新。|正在顯示上次的結果，點擊搜尋更新。
Click Search to refresh.|Klicke zum Aktualisieren auf Suchen.|Cliquez sur Rechercher pour actualiser.|Premi Cerca per aggiornare.|Pulsa Buscar para actualizar.|Clique em Buscar para atualizar.|Нажмите «Поиск», чтобы обновить.|검색을 눌러 새로 고치세요.|点击搜索刷新。|點擊搜尋更新。
Finish combat before searching.|Beende den Kampf, bevor du suchst.|Terminez le combat avant de lancer une recherche.|Finisci il combattimento prima di cercare.|Sal de combate antes de buscar.|Saia de combate antes de buscar.|Завершите бой перед поиском.|전투가 끝난 뒤 검색하세요.|请在战斗结束后搜索。|請在戰鬥結束後搜尋。
Choose a dungeon to search.|Wähle einen Dungeon für die Suche.|Choisissez un donjon à rechercher.|Scegli una spedizione da cercare.|Elige una mazmorra para buscar.|Escolha uma masmorra para buscar.|Выберите подземелье для поиска.|검색할 던전을 선택하세요.|请选择要搜索的地下城。|請選擇要搜尋的地城。
Choose a dungeon and click Search.|Wähle einen Dungeon und klicke auf Suchen.|Choisissez un donjon, puis cliquez sur Rechercher.|Scegli una spedizione e premi Cerca.|Elige una mazmorra y pulsa Buscar.|Escolha uma masmorra e clique em Buscar.|Выберите подземелье и нажмите «Поиск».|던전을 선택하고 검색을 누르세요.|选择地下城后点击搜索。|選擇地城後點擊搜尋。
Group Finder refused the search.|Die Gruppensuche hat die Anfrage abgelehnt.|La recherche de groupe a refusé la demande.|La ricerca gruppi ha rifiutato la richiesta.|El buscador de grupos rechazó la búsqueda.|O localizador de grupos recusou a busca.|Поиск группы отклонил запрос.|파티 찾기가 검색을 거부했습니다.|队伍查找器拒绝了搜索请求。|隊伍搜尋器拒絕了搜尋請求。
No response. Click Search to try again.|Keine Antwort. Klicke erneut auf Suchen.|Pas de réponse. Cliquez sur Rechercher pour réessayer.|Nessuna risposta. Premi Cerca per riprovare.|Sin respuesta. Pulsa Buscar para reintentar.|Sem resposta. Clique em Buscar para tentar de novo.|Ответа нет. Нажмите «Поиск» для повтора.|응답이 없습니다. 검색을 눌러 다시 시도하세요.|未收到响应，点击搜索重试。|未收到回應，點擊搜尋重試。
Search failed. Try again.|Suche fehlgeschlagen. Versuche es erneut.|Recherche échouée. Réessayez.|Ricerca fallita. Riprova.|La búsqueda falló. Inténtalo de nuevo.|Busca falhou. Tente novamente.|Поиск не удался. Попробуйте снова.|검색에 실패했습니다. 다시 시도하세요.|搜索失败，请重试。|搜尋失敗，請重試。
Partial results|Teilergebnisse|Résultats partiels|Risultati parziali|Resultados parciales|Resultados parciais|Неполные результаты|일부 결과|部分结果|部分結果
Some listings are temporarily unavailable. Click Search to refresh.|Einige Einträge sind vorübergehend nicht verfügbar. Klicke auf Suchen.|Certaines annonces sont indisponibles. Cliquez sur Rechercher.|Alcuni annunci non sono disponibili. Premi Cerca.|Algunos anuncios no están disponibles. Pulsa Buscar.|Alguns anúncios estão indisponíveis. Clique em Buscar.|Часть объявлений временно недоступна. Нажмите «Поиск».|일부 등록을 볼 수 없습니다. 검색을 눌러 새로 고치세요.|部分登记暂不可用，点击搜索刷新。|部分登記暫時無法使用，點擊搜尋更新。
No nearby players match your filters.|Keine Spieler in der Nähe entsprechen den Filtern.|Aucun joueur proche ne correspond aux filtres.|Nessun giocatore vicino corrisponde ai filtri.|No hay jugadores cercanos con esos filtros.|Nenhum jogador próximo corresponde aos filtros.|Рядом нет игроков, подходящих под фильтры.|근처에 필터 조건에 맞는 플레이어가 없습니다.|附近没有符合筛选条件的玩家。|附近沒有符合篩選條件的玩家。
No players match your filters.|Keine Spieler entsprechen den Filtern.|Aucun joueur ne correspond aux filtres.|Nessun giocatore corrisponde ai filtri.|No hay jugadores con esos filtros.|Nenhum jogador corresponde aos filtros.|Нет игроков, подходящих под фильтры.|필터 조건에 맞는 플레이어가 없습니다.|没有符合筛选条件的玩家。|沒有符合篩選條件的玩家。
No players found for the selected dungeons. Try Search again or choose another dungeon.|Keine Spieler für die gewählten Dungeons. Suche erneut oder wähle einen anderen Dungeon.|Aucun joueur pour les donjons choisis. Relancez la recherche ou changez de donjon.|Nessun giocatore per le spedizioni scelte. Cerca ancora o cambiane una.|Sin jugadores para las mazmorras elegidas. Repite la búsqueda o elige otra.|Sem jogadores nas masmorras escolhidas. Busque novamente ou escolha outra.|Игроки не найдены. Повторите поиск или выберите другое подземелье.|선택한 던전에 플레이어가 없습니다. 다시 검색하거나 다른 던전을 고르세요.|未找到玩家，请重新搜索或选择其他地下城。|找不到玩家，請重新搜尋或選擇其他地城。
No groups match your filters.|Keine Gruppen entsprechen den Filtern.|Aucun groupe ne correspond aux filtres.|Nessun gruppo corrisponde ai filtri.|No hay grupos con esos filtros.|Nenhum grupo corresponde aos filtros.|Нет групп, подходящих под фильтры.|필터 조건에 맞는 파티가 없습니다.|没有符合筛选条件的队伍。|沒有符合篩選條件的隊伍。
No groups found for the selected dungeons.|Keine Gruppen für die gewählten Dungeons.|Aucun groupe pour les donjons choisis.|Nessun gruppo per le spedizioni scelte.|No hay grupos para las mazmorras elegidas.|Nenhum grupo para as masmorras escolhidas.|Для выбранных подземелий группы не найдены.|선택한 던전의 파티를 찾지 못했습니다.|未找到所选地下城的队伍。|找不到所選地城的隊伍。
Unnamed player|Unbenannter Spieler|Joueur sans nom|Giocatore senza nome|Jugador sin nombre|Jogador sem nome|Игрок без имени|이름 없는 플레이어|未命名玩家|未命名玩家
Unnamed group|Unbenannte Gruppe|Groupe sans nom|Gruppo senza nome|Grupo sin nombre|Grupo sem nome|Группа без имени|이름 없는 파티|未命名队伍|未命名隊伍
Open Group Finder after combat.|Öffne die Gruppensuche nach dem Kampf.|Ouvrez la recherche de groupe après le combat.|Apri la ricerca gruppi dopo il combattimento.|Abre el buscador de grupos al salir de combate.|Abra o localizador de grupos após o combate.|Откройте поиск группы после боя.|전투가 끝난 뒤 파티 찾기를 여세요.|请在战斗结束后打开队伍查找器。|請在戰鬥結束後開啟隊伍搜尋器。
]=])

add([=[
Unlist before writing a new comment.|Entferne den Eintrag, bevor du kommentierst.|Retirez l’annonce avant de rédiger un commentaire.|Rimuovi l’annuncio prima di scrivere un commento.|Retira el anuncio antes de escribir un comentario.|Remova o anúncio antes de escrever um comentário.|Снимите объявление перед изменением комментария.|등록을 취소한 뒤 새 메모를 작성하세요.|请先取消登记，再填写新备注。|請先取消登記，再填寫新備註。
Waiting for WoW to restore its previous listing form.|Warte, bis WoW das vorige Formular wiederherstellt.|Attente du rétablissement du formulaire précédent.|Attendo il ripristino del modulo precedente.|Esperando a que WoW restaure el formulario anterior.|Aguardando o WoW restaurar o formulário anterior.|Ждём, пока WoW восстановит предыдущую форму.|WoW가 이전 등록 양식을 복원하는 중입니다.|正在等待 WoW 恢复上一个登记表单。|正在等待 WoW 還原上一個登記表單。
WoW's comment field is unavailable.|Das WoW-Kommentarfeld ist nicht verfügbar.|Le champ de commentaire de WoW est indisponible.|Il campo commento di WoW non è disponibile.|El campo de comentario de WoW no está disponible.|O campo de comentário do WoW está indisponível.|Поле комментария WoW недоступно.|WoW 메모 입력란을 사용할 수 없습니다.|WoW 的备注栏不可用。|WoW 的備註欄無法使用。
WoW requires account authentication for listing comments.|WoW verlangt ein authentifiziertes Konto für Kommentare.|WoW exige un compte authentifié pour les commentaires.|WoW richiede l’autenticazione dell’account per i commenti.|WoW exige autenticar la cuenta para añadir comentarios.|O WoW exige autenticação da conta para adicionar comentários.|Для комментариев WoW требует аутентификацию аккаунта.|등록 메모에는 WoW 계정 인증이 필요합니다.|WoW 要求验证账号才能填写备注。|WoW 要求驗證帳號才能填寫備註。
Choose at least one listing role.|Wähle mindestens eine Rolle für den Eintrag.|Choisissez au moins un rôle pour l’annonce.|Scegli almeno un ruolo per l’annuncio.|Elige al menos un rol para el anuncio.|Escolha pelo menos uma função para o anúncio.|Выберите хотя бы одну роль для объявления.|등록할 역할을 하나 이상 선택하세요.|请至少选择一个登记职责。|請至少選擇一個登記職責。
A different Blizzard listing draft is already open.|Ein anderer Blizzard-Entwurf ist bereits geöffnet.|Un autre brouillon Blizzard est déjà ouvert.|Un’altra bozza Blizzard è già aperta.|Ya hay otro borrador de Blizzard abierto.|Já há outro rascunho da Blizzard aberto.|Уже открыт другой черновик Blizzard.|블리자드의 다른 등록 초안이 이미 열려 있습니다.|已打开另一个暴雪登记草稿。|已開啟另一個暴雪登記草稿。
WoW could not prepare the listing form.|WoW konnte das Formular nicht vorbereiten.|WoW n’a pas pu préparer le formulaire.|WoW non ha potuto preparare il modulo.|WoW no pudo preparar el formulario.|O WoW não conseguiu preparar o formulário.|WoW не удалось подготовить форму объявления.|WoW가 등록 양식을 준비하지 못했습니다.|WoW 未能准备登记表单。|WoW 無法準備登記表單。
WoW could not refresh the listing form.|WoW konnte das Formular nicht aktualisieren.|WoW n’a pas pu actualiser le formulaire.|WoW non ha potuto aggiornare il modulo.|WoW no pudo actualizar el formulario.|O WoW não conseguiu atualizar o formulário.|WoW не удалось обновить форму объявления.|WoW가 등록 양식을 새로 고치지 못했습니다.|WoW 未能刷新登记表单。|WoW 無法更新登記表單。
WoW refreshed the listing form.|WoW hat das Formular aktualisiert.|WoW a actualisé le formulaire.|WoW ha aggiornato il modulo.|WoW actualizó el formulario.|O WoW atualizou o formulário.|WoW обновил форму объявления.|WoW가 등록 양식을 새로 고쳤습니다.|WoW 已刷新登记表单。|WoW 已更新登記表單。
Open the Blizzard form to add a comment.|Öffne das Blizzard-Formular, um zu kommentieren.|Ouvrez le formulaire Blizzard pour ajouter un commentaire.|Apri il modulo Blizzard per aggiungere un commento.|Abre el formulario de Blizzard para añadir un comentario.|Abra o formulário Blizzard para adicionar um comentário.|Откройте форму Blizzard, чтобы добавить комментарий.|메모를 추가하려면 블리자드 양식을 여세요.|打开暴雪表单以添加备注。|開啟暴雪表單以新增備註。
WoW has disabled the comment field for this listing.|WoW hat das Kommentarfeld für diesen Eintrag deaktiviert.|WoW a désactivé les commentaires pour cette annonce.|WoW ha disattivato i commenti per questo annuncio.|WoW desactivó los comentarios de este anuncio.|O WoW desativou os comentários deste anúncio.|WoW отключил поле комментария для этого объявления.|WoW가 이 등록의 메모 입력란을 비활성화했습니다.|WoW 已禁用此登记的备注栏。|WoW 已停用此登記的備註欄。
Listing selections changed.|Eintragsauswahl geändert.|Sélection de l’annonce modifiée.|Selezione annuncio cambiata.|Cambió la selección del anuncio.|Seleção do anúncio alterada.|Параметры объявления изменились.|등록 선택이 바뀌었습니다.|登记选项已更改。|登記選項已變更。
Open the comment field to continue.|Öffne das Kommentarfeld, um fortzufahren.|Ouvrez le commentaire pour continuer.|Apri il commento per continuare.|Abre el comentario para continuar.|Abra o comentário para continuar.|Откройте комментарий, чтобы продолжить.|계속하려면 메모 입력란을 여세요.|打开备注栏以继续。|開啟備註欄以繼續。
Only the party leader can list or unlist the party.|Nur die Gruppenleitung kann den Eintrag verwalten.|Seul le chef de groupe peut inscrire ou retirer le groupe.|Solo il capogruppo può iscrivere o rimuovere il gruppo.|Solo el líder puede anotar o retirar al grupo.|Só o líder pode inscrever ou remover o grupo.|Только лидер может создать или снять объявление.|파티장만 파티를 등록하거나 취소할 수 있습니다.|只有队长可以登记或取消登记队伍。|只有隊長可以登記或取消登記隊伍。
Finish combat before listing.|Beende den Kampf, bevor du dich einträgst.|Terminez le combat avant de vous inscrire.|Finisci il combattimento prima di iscriverti.|Sal de combate antes de anotarte.|Saia de combate antes de se inscrever.|Завершите бой перед записью.|전투가 끝난 뒤 등록하세요.|请在战斗结束后登记。|請在戰鬥結束後登記。
A listing is already active or being created.|Ein Eintrag ist aktiv oder wird gerade erstellt.|Une annonce est déjà active ou en cours de création.|Un annuncio è già attivo o in creazione.|Ya hay un anuncio activo o en proceso.|Já há um anúncio ativo ou sendo criado.|Объявление уже активно или создаётся.|이미 등록되어 있거나 등록 중입니다.|已有生效的登记或正在创建登记。|已有生效的登記或正在建立登記。
Only the party leader can list the group.|Nur die Gruppenleitung kann die Gruppe eintragen.|Seul le chef peut inscrire le groupe.|Solo il capogruppo può iscrivere il gruppo.|Solo el líder puede anotar al grupo.|Só o líder pode inscrever o grupo.|Только лидер может записать группу.|파티장만 파티를 등록할 수 있습니다.|只有队长可以登记队伍。|只有隊長可以登記隊伍。
Wait for the dungeon list to load before listing.|Warte vor dem Eintragen auf die Dungeonliste.|Attendez la liste des donjons avant de vous inscrire.|Attendi la lista delle spedizioni prima di iscriverti.|Espera la lista de mazmorras antes de anotarte.|Aguarde a lista de masmorras antes de se inscrever.|Дождитесь списка подземелий перед записью.|던전 목록이 로드된 뒤 등록하세요.|请等待地下城列表加载后再登记。|請等待地城清單載入後再登記。
Choose a dungeon first.|Wähle zuerst einen Dungeon.|Choisissez d’abord un donjon.|Scegli prima una spedizione.|Elige primero una mazmorra.|Escolha uma masmorra primeiro.|Сначала выберите подземелье.|먼저 던전을 선택하세요.|请先选择地下城。|請先選擇地城。
Too many dungeons selected.|Zu viele Dungeons ausgewählt.|Trop de donjons sélectionnés.|Troppe spedizioni selezionate.|Hay demasiadas mazmorras seleccionadas.|Masmorras demais selecionadas.|Выбрано слишком много подземелий.|던전을 너무 많이 선택했습니다.|选择的地下城过多。|選擇的地城過多。
Your party is full for %s.|Deine Gruppe ist für %s voll.|Votre groupe est complet pour %s.|Il gruppo è al completo per %s.|El grupo está lleno para %s.|O grupo está cheio para %s.|В вашей группе нет мест для %s.|%s에 참가할 파티 인원이 모두 찼습니다.|你的队伍已达到 %s 的人数上限。|你的隊伍已達到 %s 的人數上限。
WoW declined the listing. Check the selected dungeons and roles.|WoW hat den Eintrag abgelehnt. Prüfe Dungeons und Rollen.|WoW a refusé l’annonce. Vérifiez les donjons et rôles choisis.|WoW ha rifiutato l’annuncio. Controlla spedizioni e ruoli.|WoW rechazó el anuncio. Revisa las mazmorras y los roles.|O WoW recusou o anúncio. Verifique masmorras e funções.|WoW отклонил объявление. Проверьте подземелья и роли.|WoW가 등록을 거부했습니다. 선택한 던전과 역할을 확인하세요.|WoW 拒绝了登记，请检查所选地下城和职责。|WoW 拒絕了登記，請檢查所選地城和職責。
No active listing is ready to remove.|Kein aktiver Eintrag zum Entfernen.|Aucune annonce active à retirer.|Nessun annuncio attivo da rimuovere.|No hay ningún anuncio activo para retirar.|Nenhum anúncio ativo para remover.|Нет активного объявления для снятия.|취소할 활성 등록이 없습니다.|没有可取消的活动登记。|沒有可取消的有效登記。
Finish combat before unlisting.|Beende den Kampf, bevor du den Eintrag entfernst.|Terminez le combat avant de retirer l’annonce.|Finisci il combattimento prima di rimuovere l’annuncio.|Sal de combate antes de retirar el anuncio.|Saia de combate antes de remover o anúncio.|Завершите бой перед снятием объявления.|전투가 끝난 뒤 등록을 취소하세요.|请在战斗结束后取消登记。|請在戰鬥結束後取消登記。
Only the party leader can unlist the group.|Nur die Gruppenleitung kann den Eintrag entfernen.|Seul le chef peut retirer l’annonce.|Solo il capogruppo può rimuovere l’annuncio.|Solo el líder puede retirar el anuncio.|Só o líder pode remover o anúncio.|Только лидер может снять объявление.|파티장만 파티 등록을 취소할 수 있습니다.|只有队长可以取消队伍登记。|只有隊長可以取消隊伍登記。
WoW could not remove the listing. Try again.|WoW konnte den Eintrag nicht entfernen. Versuche es erneut.|WoW n’a pas pu retirer l’annonce. Réessayez.|WoW non ha potuto rimuovere l’annuncio. Riprova.|WoW no pudo retirar el anuncio. Inténtalo de nuevo.|O WoW não conseguiu remover o anúncio. Tente novamente.|WoW не удалось снять объявление. Попробуйте снова.|WoW가 등록을 취소하지 못했습니다. 다시 시도하세요.|WoW 未能取消登记，请重试。|WoW 無法取消登記，請重試。
WoW's listing controls are unavailable.|Die WoW-Eintragsfunktionen sind nicht verfügbar.|Les commandes d’annonce de WoW sont indisponibles.|I comandi di registrazione di WoW non sono disponibili.|Los controles de anuncio de WoW no están disponibles.|Os controles de anúncio do WoW estão indisponíveis.|Управление объявлениями WoW недоступно.|WoW 등록 기능을 사용할 수 없습니다.|WoW 的登记功能不可用。|WoW 的登記功能無法使用。
Review the open Blizzard listing draft before listing.|Prüfe zuerst den geöffneten Blizzard-Entwurf.|Vérifiez le brouillon Blizzard ouvert avant de vous inscrire.|Controlla la bozza Blizzard aperta prima di iscriverti.|Revisa el borrador abierto de Blizzard antes de anotarte.|Revise o rascunho aberto da Blizzard antes de se inscrever.|Перед записью проверьте открытый черновик Blizzard.|등록하기 전에 열려 있는 블리자드 초안을 확인하세요.|登记前请检查已打开的暴雪草稿。|登記前請檢查已開啟的暴雪草稿。
Choose at least one role the game accepts.|Wähle mindestens eine vom Spiel akzeptierte Rolle.|Choisissez au moins un rôle accepté par le jeu.|Scegli almeno un ruolo accettato dal gioco.|Elige al menos un rol que acepte el juego.|Escolha ao menos uma função aceita pelo jogo.|Выберите хотя бы одну роль, которую принимает игра.|게임에서 허용하는 역할을 하나 이상 선택하세요.|至少选择一个游戏允许的职责。|至少選擇一個遊戲允許的職責。
WoW could not clear the listing text. Open the comment form to review it.|WoW konnte den Text nicht löschen. Öffne das Kommentarfeld zur Prüfung.|WoW n’a pas pu effacer le texte. Ouvrez le formulaire de commentaire.|WoW non ha potuto cancellare il testo. Apri il modulo dei commenti.|WoW no pudo borrar el texto. Abre el formulario de comentario.|O WoW não conseguiu apagar o texto. Abra o formulário de comentário.|WoW не удалось очистить текст. Откройте форму комментария и проверьте его.|WoW가 등록 문구를 지우지 못했습니다. 메모 양식을 열어 확인하세요.|WoW 未能清除登记文本，请打开备注表单检查。|WoW 無法清除登記文字，請開啟備註表單檢查。
This listing changed. Search again to refresh it.|Dieser Eintrag hat sich geändert. Suche erneut.|Cette annonce a changé. Relancez la recherche.|Questo annuncio è cambiato. Cerca di nuovo.|El anuncio cambió. Vuelve a buscar.|O anúncio mudou. Busque novamente.|Объявление изменилось. Повторите поиск.|등록 내용이 변경되었습니다. 다시 검색하세요.|登记内容已更改，请重新搜索。|登記內容已變更，請重新搜尋。
WoW could not open the whisper field.|WoW konnte den Flüsterchat nicht öffnen.|WoW n’a pas pu ouvrir le champ de chuchotement.|WoW non ha potuto aprire il campo sussurro.|WoW no pudo abrir el campo de susurro.|O WoW não conseguiu abrir o campo de sussurro.|WoW не удалось открыть личный чат.|WoW가 귓속말 입력란을 열지 못했습니다.|WoW 未能打开密语输入栏。|WoW 無法開啟密語輸入欄。
Finish combat before inviting or asking to join.|Beende den Kampf, bevor du einlädst oder anfragst.|Terminez le combat avant d’inviter ou de demander à rejoindre.|Finisci il combattimento prima di invitare o chiedere di entrare.|Sal de combate antes de invitar o pedir sitio.|Saia de combate antes de convidar ou pedir vaga.|Завершите бой перед приглашением или запросом в группу.|전투가 끝난 뒤 초대하거나 참가를 요청하세요.|请在战斗结束后邀请或申请加入。|請在戰鬥結束後邀請或申請加入。
The listing action changed. Try again.|Die Aktion hat sich geändert. Versuche es erneut.|L’action a changé. Réessayez.|L’azione è cambiata. Riprova.|La acción cambió. Inténtalo de nuevo.|A ação mudou. Tente novamente.|Доступное действие изменилось. Попробуйте снова.|등록에 가능한 동작이 바뀌었습니다. 다시 시도하세요.|登记操作已更改，请重试。|登記操作已變更，請重試。
You cannot invite players right now.|Du kannst gerade keine Spieler einladen.|Vous ne pouvez pas inviter de joueurs pour le moment.|Non puoi invitare giocatori al momento.|Ahora mismo no puedes invitar jugadores.|Você não pode convidar jogadores agora.|Сейчас нельзя приглашать игроков.|지금은 플레이어를 초대할 수 없습니다.|目前无法邀请玩家。|目前無法邀請玩家。
Could not verify an open slot in your party.|Ein freier Gruppenplatz konnte nicht bestätigt werden.|Impossible de confirmer une place libre dans le groupe.|Impossibile verificare un posto libero nel gruppo.|No se pudo confirmar una plaza libre en el grupo.|Não foi possível confirmar uma vaga no grupo.|Не удалось проверить наличие места в вашей группе.|파티에 빈자리가 있는지 확인하지 못했습니다.|无法确认队伍有空位。|無法確認隊伍有空位。
Your party has no room for this dungeon.|Deine Gruppe ist für diesen Dungeon voll.|Votre groupe est complet pour ce donjon.|Il gruppo è al completo per questa spedizione.|El grupo está lleno para esta mazmorra.|O grupo está cheio para esta masmorra.|В вашей группе нет свободного места для этого подземелья.|이 던전에 참가할 파티 인원이 모두 찼습니다.|你的队伍已达到此地下城的人数上限。|你的隊伍已達到此地城的人數上限。
WoW could not suggest the invite to your leader.|WoW konnte der Gruppenleitung keine Einladung vorschlagen.|WoW n’a pas pu suggérer l’invitation au chef.|WoW non ha potuto suggerire l’invito al capogruppo.|WoW no pudo sugerir la invitación al líder.|O WoW não conseguiu sugerir o convite ao líder.|WoW не удалось предложить приглашение лидеру.|WoW가 파티장에게 초대를 제안하지 못했습니다.|WoW 未能向队长建议邀请。|WoW 無法向隊長建議邀請。
WoW could not send the party invite.|WoW konnte die Gruppeneinladung nicht senden.|WoW n’a pas pu envoyer l’invitation de groupe.|WoW non ha potuto inviare l’invito.|WoW no pudo enviar la invitación al grupo.|O WoW não conseguiu enviar o convite.|WoW не удалось отправить приглашение.|WoW가 파티 초대를 보내지 못했습니다.|WoW 未能发送队伍邀请。|WoW 無法傳送隊伍邀請。
Invite requested. WoW could not send the follow-up whisper.|Einladung angefragt. WoW konnte die Flüsternachricht nicht senden.|Invitation demandée. WoW n’a pas pu envoyer le chuchotement.|Invito richiesto. WoW non ha potuto inviare il sussurro.|Invitación solicitada. WoW no pudo enviar el susurro.|Convite solicitado. O WoW não conseguiu enviar o sussurro.|Приглашение запрошено. WoW не удалось отправить личное сообщение.|초대를 요청했지만 WoW가 귓속말을 보내지 못했습니다.|已请求邀请，但 WoW 未能发送后续密语。|已請求邀請，但 WoW 無法傳送後續密語。
WoW could not request an invite to the group.|WoW konnte keine Einladung zur Gruppe anfragen.|WoW n’a pas pu demander une invitation au groupe.|WoW non ha potuto richiedere un invito al gruppo.|WoW no pudo pedir una invitación al grupo.|O WoW não conseguiu pedir convite ao grupo.|WoW не удалось запросить приглашение в группу.|WoW가 파티 초대를 요청하지 못했습니다.|WoW 未能请求队伍邀请。|WoW 無法請求隊伍邀請。
WoW could not send the join whisper.|WoW konnte die Beitrittsnachricht nicht flüstern.|WoW n’a pas pu chuchoter la demande de rejoindre.|WoW non ha potuto inviare la richiesta via sussurro.|WoW no pudo enviar el susurro para unirte.|O WoW não conseguiu enviar o pedido de vaga.|WoW не удалось написать лидеру группы.|WoW가 참가 요청 귓속말을 보내지 못했습니다.|WoW 未能发送入队密语。|WoW 無法傳送入隊密語。
]=])
