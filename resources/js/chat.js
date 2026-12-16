/*
 * WhatsApp-style chat UI (student / lecturer / supervisor share this file).
 * Server contract: see Message::toChatPayload() and ChatController.
 * Realtime events come from app.js as window events: chat:message, chat:deleted, chat:read, chat:presence, chat:reconnected.
 */
import { createMessageItemRenderer } from './chat/message-item';

const EMOJIS = ['😀','😁','😂','🤣','😊','😍','😘','😎','🤔','😅','😉','🙂','🙃','😢','😭','😡','👍','👎','👏','🙏','💪','🙌','👌','✌️','🔥','🎉','✅','❌','⭐','💯','❤️','💙','📎','📄','📷','📅','⏰','🕒','📌','💡','👋','🤝','😴','🤒','🙈','🥲','😇','🤗'];
const CHAT_CACHE_ENABLED = import.meta.env.VITE_CHAT_CACHE_ENABLED !== 'false';
const CHAT_OUTBOX_DB_NAME = 'smart-elogbook-chat-outbox';
const CHAT_OUTBOX_STORE_NAME = 'outbox';
const chatCache = new Map();
const chatCacheAliases = new Map();
const chatDrafts = new Map();
const chatOutboxWrites = new Map();
const pageRequests = new Map();
const hoverTimers = new WeakMap();
const idleCacheChannels = new Map();
let chatOutboxDbPromise = null;
let chatOutboxRestoreFailed = false;
let chatOutboxLoggingOut = false;
let activeNavigation = null;
let navigationSequence = 0;
let cacheGeneration = 0;
let preloadStarted = false;
let lastChatUrl = window.location.href;

const cacheKeyFor = (config) => config?.conversationId
	? `${config.role}:${config.conversationId}`
	: null;

const persistentChatKeyFor = (config) => config?.conversationId && config?.currentUserId
	? `${config.role}:${config.currentUserId}:${config.conversationId}`
	: null;

const openChatOutbox = () => {
	if (! window.indexedDB) return Promise.reject(new Error('Browser storage is not available.'));
	if (! chatOutboxDbPromise) {
		chatOutboxDbPromise = new Promise((resolve, reject) => {
			const request = window.indexedDB.open(CHAT_OUTBOX_DB_NAME, 1);
			let settled = false;
			request.onupgradeneeded = () => {
				const database = request.result;
				if (! database.objectStoreNames.contains(CHAT_OUTBOX_STORE_NAME)) {
					database.createObjectStore(CHAT_OUTBOX_STORE_NAME, { keyPath: 'key' });
				}
			};
			request.onsuccess = () => {
				if (settled) {
					request.result.close();
					return;
				}
				settled = true;
				request.result.onversionchange = () => {
					request.result.close();
					chatOutboxDbPromise = null;
				};
				resolve(request.result);
			};
			request.onerror = () => {
				if (settled) return;
				settled = true;
				reject(request.error || new Error('Could not open browser storage.'));
			};
			request.onblocked = () => {
				if (settled) return;
				settled = true;
				reject(new Error('Browser storage is busy in another tab.'));
			};
		}).catch((error) => {
			chatOutboxDbPromise = null;
			throw error;
		});
	}

	return chatOutboxDbPromise;
};

const readChatOutbox = async (key) => {
	const database = await openChatOutbox();

	return new Promise((resolve, reject) => {
		const transaction = database.transaction(CHAT_OUTBOX_STORE_NAME, 'readonly');
		const request = transaction.objectStore(CHAT_OUTBOX_STORE_NAME).get(key);
		request.onsuccess = () => resolve(request.result || null);
		request.onerror = () => reject(request.error || new Error('Could not read saved messages.'));
		transaction.onabort = () => reject(transaction.error || new Error('Could not read saved messages.'));
	});
};

const waitForChatOutboxWrites = async (key = null) => {
	const writes = key
		? [chatOutboxWrites.get(key)].filter(Boolean)
		: [...chatOutboxWrites.values()];
	for (const write of writes) {
		try {
			await write;
		} catch (error) {
			console.error('A queued chat outbox write failed before cleanup.', error);
		}
	}
};

const writeChatOutbox = (key, session) => {
	const retries = (session?.retries || []).filter((entry) => Array.isArray(entry) && entry[1] && ! entry[1].clarification);
	const retryIds = new Set(retries.map(([id]) => String(id)));
	const pendingMessages = (session?.messages || [])
		.filter((message) => retryIds.has(String(message.message_id)))
		.map((message) => ({
			...message,
			autoRetry: !! message.pending || message.autoRetry !== false,
			savedLocally: true,
		}));
	const record = {
		key,
		draft: session?.draft || '',
		attachments: session?.attachments || [],
		retries,
		pendingMessages,
	};
	const hasContent = !! record.draft || record.attachments.length > 0 || pendingMessages.length > 0;

	const persist = async () => {
		const database = await openChatOutbox();

		return new Promise((resolve, reject) => {
			const transaction = database.transaction(CHAT_OUTBOX_STORE_NAME, 'readwrite');
			const store = transaction.objectStore(CHAT_OUTBOX_STORE_NAME);
			if (hasContent) store.put(record);
			else store.delete(key);
			transaction.oncomplete = resolve;
			transaction.onerror = () => reject(transaction.error || new Error('Could not save this message on the device.'));
			transaction.onabort = () => reject(transaction.error || new Error('Could not save this message on the device.'));
		});
	};

	const previous = chatOutboxWrites.get(key);
	const write = previous ? previous.then(persist, persist) : persist();
	chatOutboxWrites.set(key, write);
	write.then(
		() => { if (chatOutboxWrites.get(key) === write) chatOutboxWrites.delete(key); },
		() => { if (chatOutboxWrites.get(key) === write) chatOutboxWrites.delete(key); },
	);

	return write;
};

const deleteChatOutbox = async (key) => {
	await waitForChatOutboxWrites(key);
	const database = await openChatOutbox();

	return new Promise((resolve, reject) => {
		const transaction = database.transaction(CHAT_OUTBOX_STORE_NAME, 'readwrite');
		transaction.objectStore(CHAT_OUTBOX_STORE_NAME).delete(key);
		transaction.oncomplete = resolve;
		transaction.onerror = () => reject(transaction.error || new Error('Could not clear saved messages.'));
		transaction.onabort = () => reject(transaction.error || new Error('Could not clear saved messages.'));
	});
};

const clearPersistentChatOutbox = async () => {
	await waitForChatOutboxWrites();
	const database = await openChatOutbox();

	return new Promise((resolve, reject) => {
		const transaction = database.transaction(CHAT_OUTBOX_STORE_NAME, 'readwrite');
		transaction.objectStore(CHAT_OUTBOX_STORE_NAME).clear();
		transaction.oncomplete = resolve;
		transaction.onerror = () => reject(transaction.error || new Error('Could not clear saved messages.'));
		transaction.onabort = () => reject(transaction.error || new Error('Could not clear saved messages.'));
	});
};

const createClientMessageId = () => {
	if (window.crypto?.randomUUID) return window.crypto.randomUUID();
	return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (character) => {
		const random = Math.random() * 16 | 0;
		return (character === 'x' ? random : (random & 0x3 | 0x8)).toString(16);
	});
};

const draftOnly = (session) => ({
	draft: session?.draft || '',
	attachments: session?.attachments || [],
	clarificationDraft: session?.clarificationDraft ?? null,
	retries: session?.retries || [],
	pendingMessages: (session?.messages || []).filter((message) => String(message.message_id).startsWith('tmp-')),
});

const restoreOutboxSession = (data, record) => {
	const retries = new Map((record?.retries || []).map(([id, args]) => [String(id), args]));
	const messages = new Map((data?.messages || []).map((message) => [String(message.message_id), message]));
	(record?.pendingMessages || []).forEach((message) => {
		const id = String(message.message_id);
		messages.set(id, {
			...message,
			pending: false,
			failed: true,
			autoRetry: !! message.pending || message.autoRetry !== false,
			savedLocally: true,
		});
	});

	return {
		messages: [...messages.values()],
		hasOlder: !! data?.messagesHasMore,
		draft: record?.draft ?? data?.draft ?? '',
		attachments: record?.attachments || [],
		clarificationDraft: data?.clarificationDraft ?? null,
		retries: [...retries.entries()],
	};
};

const setChatDraft = (key, draft) => {
	if (! key) return;
	chatDrafts.delete(key);
	chatDrafts.set(key, draft);
	while (chatDrafts.size > 10) chatDrafts.delete(chatDrafts.keys().next().value);
};

const setChatCache = (key, entry) => {
	if (! CHAT_CACHE_ENABLED || ! key) return;
	chatCache.delete(key);
	chatCache.set(key, entry);
	while (chatCache.size > 10) {
		const oldest = chatCache.keys().next().value;
		chatCache.delete(oldest);
		for (const [href, alias] of chatCacheAliases) if (alias === oldest) chatCacheAliases.delete(href);
	}
	syncIdleCacheChannels();
};

const cacheEntryForHref = (href) => {
	const key = chatCacheAliases.get(href);
	if (! key) return null;
	const entry = chatCache.get(key);
	if (! entry) {
		chatCacheAliases.delete(href);
		return null;
	}
	chatCache.delete(key);
	chatCache.set(key, entry);
	return entry;
};

const clearChatCache = () => {
	cacheGeneration++;
	idleCacheChannels.forEach((channel, name) => window.Echo?.leave(name));
	idleCacheChannels.clear();
	chatCache.clear();
	chatCacheAliases.clear();
	chatDrafts.clear();
};

const sessionForCacheEntry = (entry) => {
	if (entry.session) return entry.session;
	const doc = new DOMParser().parseFromString(entry.html, 'text/html');
	const root = doc.getElementById('cm-root');
	const data = root ? jsonFromRoot(root, 'cm-chat-data', null) : null;
	return {
		messages: data?.messages || [],
		hasOlder: !! data?.messagesHasMore,
		scrollTop: 0,
		draft: data?.draft || '',
		attachments: [],
		clarificationDraft: data?.clarificationDraft || null,
		retries: [],
	};
};

function updateRealtime(eventName, payload) {
	const id = Number(payload?.conversation_id || payload?.message?.conversation_id);
	if (! id) return;
	for (const entry of chatCache.values()) {
		if (Number(entry.conversationId) !== id) continue;
		const session = sessionForCacheEntry(entry);
		const messages = session.messages || [];

		if (eventName === 'MessageSent' && payload.message) {
			if (! messages.some((message) => String(message.message_id) === String(payload.message.message_id))) {
				messages.push(payload.message);
			}
		} else if (eventName === 'MessageDeleted' && payload.message) {
			const target = messages.find((message) => String(message.message_id) === String(payload.message.message_id));
			if (target) Object.assign(target, { deleted: true, attachment: null, message: null, type: 'text' });
		} else if (eventName === 'MessagesRead' && payload.read) {
			messages.forEach((message) => {
				if (message.sender_type === entry.currentUserType
					&& Number(message.sender_id) === Number(entry.currentUserId)
					&& Number(message.message_id) <= Number(payload.read.up_to)) {
					message.read_at = payload.read.read_at;
				}
			});
		} else if (eventName === 'ClarificationEntryUpdated') {
			messages.forEach((message) => {
				const status = payload.statuses?.[message.message_id];
				if (message.type !== 'clarification' || !status) return;
				message.clarification?.entries?.forEach((item) => {
					if (Number(item.entry_id) === Number(payload.entry_id)) item.status = status;
				});
			});
		}

		entry.session = { ...session, messages };
	}
}

function prepareChatMarkup(root, data) {
	const draft = data?.clarificationDraft || null;
	let strip = root.querySelector('#cm-clarification-draft');
	if (! draft) {
		strip?.remove();
	} else {
		if (! strip) {
			strip = document.createElement('div');
			strip.id = 'cm-clarification-draft';
			strip.className = 'cm-request-draft';
			strip.innerHTML = '<span class="cm-request-draft-icon"><i class="fa-regular fa-circle-question"></i></span><span class="cm-request-draft-copy"><strong></strong><small></small></span><a class="cm-request-edit">Edit</a>';
			root.querySelector('.cm-main .cm-composer')?.before(strip);
		}
		const count = Array.isArray(draft.entries) ? draft.entries.length : 0;
		strip.querySelector('strong').textContent = `Clarification request · Week ${draft.week}`;
		strip.querySelector('small').textContent = `${count} ${count === 1 ? 'entry' : 'entries'}${draft.attendance ? ' + attendance' : ''} · reply by ${draft.reply_by_label || draft.reply_by}`;
		const edit = strip.querySelector('.cm-request-edit');
		edit.href = data.clarificationEditUrl || '#';
	}
	const input = root.querySelector('#cm-input');
	const attach = root.querySelector('#cm-attach');
	if (input && attach) {
		input.placeholder = draft ? 'Add an optional personal note...' : 'Type your message...';
		attach.hidden = !! draft;
	}
}

function syncIdleCacheChannels() {
	if (! window.Echo) return;
	const rootExists = !! document.getElementById('cm-root');
	const activeId = rootExists ? Number(window.CHAT_CONFIG?.conversationId || 0) : -1;
	const wanted = new Set((rootExists ? [...chatCache.values()] : [])
		.filter((entry) => Number(entry.conversationId) !== activeId)
		.map((entry) => `private-conversation.${entry.conversationId}`));

	for (const [name, channel] of idleCacheChannels) {
		if (wanted.has(name)) continue;
		window.Echo.leave(name);
		idleCacheChannels.delete(name);
	}
	for (const name of wanted) {
		if (idleCacheChannels.has(name)) continue;
		const channel = window.Echo.private(name);
		channel.listen('MessageSent', (event) => updateRealtime('MessageSent', event));
		channel.listen('MessageDeleted', (event) => updateRealtime('MessageDeleted', event));
		channel.listen('MessagesRead', (event) => updateRealtime('MessagesRead', event));
		channel.listen('ClarificationEntryUpdated', (event) => updateRealtime('ClarificationEntryUpdated', event));
		idleCacheChannels.set(name, channel);
	}
}

const jsonFromRoot = (root, id, fallback) => {
	const source = root.querySelector(`#${id}`);
	return source ? JSON.parse(source.textContent) : fallback;
};

const saveActiveSnapshot = () => {
	if (! activeNavigation?.dispose) return null;
	if (activeNavigation.isLoading?.()) return null;
	const snapshot = activeNavigation.dispose.snapshot?.() || null;
	const config = window.CHAT_CONFIG;
	const key = cacheKeyFor(config);
	if (snapshot && key) setChatDraft(key, draftOnly(snapshot));
	const outboxKey = persistentChatKeyFor(config);
	if (snapshot && outboxKey && ! chatOutboxLoggingOut) {
		writeChatOutbox(outboxKey, snapshot).catch((error) => console.error('Could not save the chat outbox on this device.', error));
	}
	if (key && activeNavigation.html) {
		const entry = chatCache.get(key) || { finalUrl: window.location.href };
		entry.html = activeNavigation.html;
		entry.session = snapshot || entry.session || null;
		entry.finalUrl = window.location.href;
		setChatCache(key, entry);
	}
	return snapshot;
};

const fetchChatPage = (href) => {
	if (pageRequests.has(href)) return pageRequests.get(href);
	const request = fetch(href, {
		credentials: 'same-origin',
		headers: { 'X-Requested-With': 'XMLHttpRequest', Accept: 'text/html' },
	}).then(async (response) => {
		if (! response.ok) {
			const error = new Error(response.status === 403 || response.status === 404
				? 'You no longer have access to this conversation.'
				: 'Unable to open this conversation. Please try again.');
			error.status = response.status;
			throw error;
		}
		if (! (response.headers.get('content-type') || '').includes('text/html')) {
			throw new Error('The conversation could not be opened.');
		}
		return { html: await response.text(), finalUrl: response.url };
	}).finally(() => pageRequests.delete(href));
	pageRequests.set(href, request);
	return request;
};

const updateActiveContact = (root, nextSide, config, href) => {
	const path = new URL(href, window.location.href).pathname;
	nextSide.querySelectorAll('.cm-contact').forEach((nextLink) => {
		const selector = nextLink.dataset.studentId
			? `.cm-contact[data-student-id="${nextLink.dataset.studentId}"]`
			: null;
		const currentLink = selector
			? root.querySelector(selector)
			: Array.from(root.querySelectorAll('.cm-contact')).find((link) => link.dataset.name === nextLink.dataset.name);
		if (! currentLink) return;
		currentLink.href = nextLink.href;
		if (nextLink.dataset.conversationId) currentLink.dataset.conversationId = nextLink.dataset.conversationId;
		else delete currentLink.dataset.conversationId;
		currentLink.classList.toggle('active', nextLink.classList.contains('active'));
	});
	root.querySelectorAll('.cm-switch a').forEach((link) => {
		const matchesPath = new URL(link.href, window.location.href).pathname === path;
		link.classList.toggle('active', !! matchesPath);
	});
};

const updatePendingSelection = (root, href) => {
	const path = new URL(href, window.location.href).pathname;
	const links = [...root.querySelectorAll('.cm-contact[href], .cm-switch a[href]')];
	const matches = (link) => new URL(link.href, window.location.href).pathname === path;
	const selected = links.find(matches);
	root.querySelectorAll('.cm-contact[href], .cm-switch a[href]').forEach((link) => {
		link.classList.toggle('active', matches(link));
	});

	if (! selected) return;
	const contact = selected.matches('.cm-contact')
		? selected
		: links.find((link) => link.matches('.cm-contact') && matches(link));
	const title = contact?.querySelector('.cm-row1 > b, .cm-ct > b')?.textContent.trim()
		|| selected.dataset.name
		|| selected.textContent.trim();
	const subtitle = contact?.querySelector('.cm-ct > small')?.textContent.trim() || '';
	const header = root.querySelector('.cm-head');
	const name = header?.querySelector('.cm-ht > b');
	const avatar = header?.querySelector('.cm-avatar');
	const sourceAvatar = contact?.querySelector('.cm-avatar');
	const details = header?.querySelector('.cm-ht');
	const status = header?.querySelector('#cm-status');
	const statusText = header?.querySelector('#cm-status-text');
	const typing = header?.querySelector('#cm-typing');

	if (name) name.textContent = title;
	if (avatar && sourceAvatar) {
		avatar.className = sourceAvatar.className;
		const sourceImg = sourceAvatar.querySelector('img');
		if (sourceImg) {
			avatar.textContent = '';
			const img = document.createElement('img');
			img.src = sourceImg.src;
			img.alt = sourceImg.alt || title;
			img.className = 'cm-avatar-img';
			avatar.appendChild(img);
		} else {
			avatar.textContent = sourceAvatar.textContent.trim();
		}
	} else if (avatar) {
		avatar.className = 'cm-avatar cm-tone-blue';
		avatar.textContent = title.split(/\s+/).slice(0, 2).map((part) => part[0] || '').join('').toUpperCase();
	}
	if (details && (subtitle || details.querySelector(':scope > small'))) {
		let small = details.querySelector(':scope > small');
		if (! small) {
			small = document.createElement('small');
			details.insertBefore(small, status);
		}
		small.textContent = subtitle;
		small.hidden = ! subtitle;
	}
	status?.classList.remove('on');
	if (statusText) statusText.textContent = 'Offline';
	if (typing) {
		typing.hidden = true;
		typing.textContent = '';
	}
};

const renderChatPage = (html, finalUrl, push, restoredSession = null) => {
	const doc = new DOMParser().parseFromString(html, 'text/html');
	const nextRoot = doc.getElementById('cm-root');
	if (! nextRoot) return false;
	delete nextRoot.dataset.chatOutboxHydrated;
	delete nextRoot.dataset.chatOutboxHydrating;

	const config = jsonFromRoot(nextRoot, 'cm-chat-config', null);
	const data = jsonFromRoot(nextRoot, 'cm-chat-data', null);
	const list = jsonFromRoot(nextRoot, 'cm-chat-list', null);
	const key = cacheKeyFor(config);
	const savedDraft = key ? chatDrafts.get(key) : null;
	const session = restoredSession || savedDraft || null;
	if (data && session) {
		if (session.messages) data.messages = session.messages;
		if (session.pendingMessages?.length) {
			const messages = data.messages || [];
			session.pendingMessages.forEach((message) => {
				if (! messages.some((item) => String(item.message_id) === String(message.message_id))) messages.push(message);
			});
			data.messages = messages;
		}
		if (typeof session.hasOlder === 'boolean') data.messagesHasMore = session.hasOlder;
		data.draft = session.draft ?? data.draft;
		if (Object.prototype.hasOwnProperty.call(session, 'clarificationDraft')) {
			data.clarificationDraft = session.clarificationDraft;
		}
	}
	prepareChatMarkup(nextRoot, data);

	const currentRoot = document.getElementById('cm-root');
	if (! currentRoot) return false;
	const side = currentRoot.querySelector('.cm-side');
	const nextSide = nextRoot.querySelector('.cm-side');
	if (! side || ! nextSide) return false;
	const currentMain = currentRoot.querySelector('.cm-main');
	const nextMain = nextRoot.querySelector('.cm-main');
	const preserveMain = !! (currentMain && nextMain);

	saveActiveSnapshot();
	activeNavigation?.dispose?.();
	activeNavigation = null;
	currentRoot.className = nextRoot.className;
	if (preserveMain) {
		['.cm-composer', '#cm-tray', '#cm-rec'].forEach((selector) => {
			const currentPart = currentMain.querySelector(selector);
			const nextPart = nextMain.querySelector(selector);
			if (currentPart && nextPart) nextPart.replaceWith(currentPart);
		});
		currentMain.replaceChildren(...Array.from(nextMain.childNodes));
	}
	const nextChildren = Array.from(nextRoot.children).filter((child) => child !== nextSide);
	Array.from(currentRoot.children).forEach((child) => {
		if (child !== side && (! preserveMain || child !== currentMain)) child.remove();
	});
	nextChildren.forEach((child) => {
		if (preserveMain && child === nextMain) currentRoot.appendChild(currentMain);
		else currentRoot.appendChild(document.importNode(child, true));
	});

	window.CHAT_CONFIG = config;
	window.CHAT_DATA = data;
	window.CHAT_LIST = list;
	const composer = currentRoot.querySelector('#cm-form');
	const input = currentRoot.querySelector('#cm-input');
	const tray = currentRoot.querySelector('#cm-tray');
	const recorder = currentRoot.querySelector('#cm-rec');
	if (composer) {
		delete composer.dataset.clarificationSending;
		composer.hidden = false;
		composer.removeAttribute('aria-busy');
		composer.querySelectorAll('button, input, textarea, select').forEach((control) => { control.disabled = false; });
		const send = composer.querySelector('#cm-send');
		if (send) send.disabled = false;
		composer.querySelectorAll('.cm-menu, .cm-emoji').forEach((menu) => { menu.hidden = true; });
	}
	if (input) {
		input.value = data?.draft || '';
		input.style.height = '';
		input.placeholder = data?.clarificationDraft ? 'Add an optional personal note...' : 'Type your message...';
	}
	const attach = currentRoot.querySelector('#cm-attach');
	if (attach) attach.hidden = !! data?.clarificationDraft;
	if (tray) {
		tray.replaceChildren();
		tray.hidden = true;
	}
	if (recorder) recorder.hidden = true;
	currentRoot.querySelector('.cm-clarification-draft')?.removeAttribute('hidden');
	syncIdleCacheChannels();
	if (push) history.pushState({ chat: true }, '', finalUrl);
	lastChatUrl = finalUrl;
	document.title = doc.title;
	updateActiveContact(currentRoot, nextSide, config, finalUrl);

	if (key && CHAT_CACHE_ENABLED) {
		setChatCache(key, {
			html,
			finalUrl,
			session: session || null,
			role: config.role,
			conversationId: Number(config.conversationId),
			currentUserType: data?.me?.type,
			currentUserId: Number(config.currentUserId),
		});
		chatCacheAliases.set(finalUrl, key);
	}

	document.dispatchEvent(new CustomEvent('chat:conversation-changed'));
	activeRoot = null;
	boot(session);
	return true;
};

const openChatPage = async (href, { push = true, fromHistory = false } = {}) => {
	const sequence = ++navigationSequence;
	const currentUrl = lastChatUrl || window.location.href;
	const cacheEntry = cacheEntryForHref(href);
	const currentRoot = document.getElementById('cm-root');
	if (! currentRoot) return;

	if (activeNavigation?.isRecording?.()) {
		if (! window.confirm('A voice recording is in progress. Discard it and switch conversations?')) {
			if (navigationSequence === sequence) navigationSequence--;
			if (fromHistory) history.pushState({ chat: true }, '', currentUrl);
			return;
		}
		activeNavigation.stopRecording?.();
	}

	saveActiveSnapshot();
	if (cacheEntry) {
		const url = cacheEntry.finalUrl || href;
		if (renderChatPage(cacheEntry.html, url, push, cacheEntry.session)) {
			history.replaceState({ chat: true }, '', url);
			lastChatUrl = url;
			if (cacheEntry.session) setChatDraft(cacheKeyFor(window.CHAT_CONFIG), draftOnly(cacheEntry.session));
			refreshCachedChat();
			return;
		}
	}

	updatePendingSelection(currentRoot, href);
	activeNavigation?.setLoading?.(true);
	const loading = showChatSkeleton(currentRoot, sequence, () => {
		openChatPage(href, { push, fromHistory });
	});
	try {
		const response = await fetchChatPage(href);
		if (sequence !== navigationSequence) return;
		loading?.clear();
		const doc = new DOMParser().parseFromString(response.html, 'text/html');
		if (! doc.getElementById('cm-root')) {
			clearChatCache();
			window.location.assign(response.finalUrl);
			return;
		}
		if (! renderChatPage(response.html, response.finalUrl, push)) {
			throw new Error('The conversation view could not be rendered.');
		}
		chatCacheAliases.set(href, cacheKeyFor(window.CHAT_CONFIG));
		if (window.CHAT_CONFIG) {
			const key = cacheKeyFor(window.CHAT_CONFIG);
			const entry = chatCache.get(key);
			if (entry) {
				entry.html = response.html;
				entry.finalUrl = response.finalUrl;
				setChatCache(key, entry);
			}
		}
	} catch (error) {
		if (sequence !== navigationSequence) return;
		if (error.status === 401 || error.status === 403 || error.status === 404 || error.status === 419) {
			clearChatCache();
		}
		if (loading) loading.fail();
		else showChatLoadFailureFallback(currentRoot, () => openChatPage(href, { push, fromHistory }));
	}
};

function createChatLoadError(retry) {
	const error = document.createElement('div');
	error.className = 'cm-load-error';
	const message = document.createElement('p');
	message.textContent = "Couldn't load this chat";
	const button = document.createElement('button');
	button.type = 'button';
	button.textContent = 'Retry';
	button.addEventListener('click', retry, { once: true });
	error.append(message, button);
	return error;
}

function showChatLoadFailureFallback(root, retry) {
	const parent = window.matchMedia('(max-width: 899px)').matches
		? root.querySelector('.cm-side')
		: root.querySelector('.cm-ph') || root.querySelector('.cm-side');
	if (! parent) return;
	parent.querySelector('.cm-load-error-fallback')?.remove();
	const error = createChatLoadError(retry);
	error.classList.add('cm-load-error-fallback');
	parent.prepend(error);
}

function showChatSkeleton(root, sequence, retry) {
	root.querySelector('.cm-load-error-fallback')?.remove();
	const list = root.querySelector('.cm-list');
	if (! list) return null;

	const skeletonVisible = !! list.querySelector('.cm-loading-skeleton');
	list.classList.remove('cm-load-failed');
	list.classList.add('cm-loading');
	list.setAttribute('aria-busy', 'true');
	if (! skeletonVisible) list.replaceChildren();

	const composer = root.querySelector('#cm-form');
	if (composer) {
		composer.setAttribute('aria-busy', 'true');
		composer.querySelectorAll('button, input, textarea, select').forEach((control) => { control.disabled = true; });
		const input = composer.querySelector('#cm-input');
		if (input) {
			input.value = '';
			input.placeholder = 'Loading chat...';
		}
	}
	const tray = root.querySelector('#cm-tray');
	if (tray) tray.hidden = true;
	root.querySelector('#cm-clarification-draft')?.setAttribute('hidden', '');
	root.querySelector('#cm-rec')?.setAttribute('hidden', '');
	root.querySelector('#cm-offline')?.setAttribute('hidden', '');
	root.querySelector('#cm-newpill')?.setAttribute('hidden', '');
	root.querySelector('#cm-toast')?.setAttribute('hidden', '');

	const timer = setTimeout(() => {
		if (sequence !== navigationSequence || !list.isConnected || !list.classList.contains('cm-loading')) return;
		if (list.querySelector('.cm-loading-skeleton')) return;
		const skeleton = document.createElement('div');
		skeleton.className = 'cm-loading-skeleton';
		skeleton.setAttribute('role', 'status');
		skeleton.setAttribute('aria-label', 'Loading conversation');
		skeleton.innerHTML = '<span class="cm-skeleton-bubble"></span><span class="cm-skeleton-bubble"></span><span class="cm-skeleton-bubble"></span>';
		list.appendChild(skeleton);
	}, 150);

	return {
		clear: () => clearTimeout(timer),
		fail: () => {
			clearTimeout(timer);
			if (!list.isConnected || sequence !== navigationSequence) return;
			list.classList.remove('cm-loading');
			list.classList.add('cm-load-failed');
			list.setAttribute('aria-busy', 'false');
			list.replaceChildren();
			list.appendChild(createChatLoadError(retry));
		},
	};
}

const warmChatPage = async (href) => {
	if (! CHAT_CACHE_ENABLED || cacheEntryForHref(href) || pageRequests.has(href)) return;
	if (new URL(href, window.location.href).pathname.includes('/messages/with/')) return;
	const generation = cacheGeneration;
	try {
		const response = await fetchChatPage(href);
		if (generation !== cacheGeneration) return;
		const doc = new DOMParser().parseFromString(response.html, 'text/html');
		const root = doc.getElementById('cm-root');
		if (! root) return;
		const config = jsonFromRoot(root, 'cm-chat-config', null);
		const data = jsonFromRoot(root, 'cm-chat-data', null);
		const key = cacheKeyFor(config);
		if (! key) return;
		const entry = {
			html: response.html,
			finalUrl: response.finalUrl,
			session: null,
			role: config.role,
			conversationId: Number(config.conversationId),
			currentUserType: data?.me?.type,
			currentUserId: Number(config.currentUserId),
		};
		setChatCache(key, entry);
		chatCacheAliases.set(href, key);
		chatCacheAliases.set(response.finalUrl, key);
	} catch (_) {}
};

const startRecentPreloads = async () => {
	if (! CHAT_CACHE_ENABLED || preloadStarted) return;
	preloadStarted = true;
	const root = document.getElementById('cm-root');
	const hrefs = Array.from(root?.querySelectorAll('.cm-contact[href]') || [])
		.filter((link) => ! link.classList.contains('disabled'))
		.filter((link) => link.href !== window.location.href
			&& link.dataset.conversationId !== String(window.CHAT_CONFIG?.conversationId || ''))
		.map((link) => link.href)
		.slice(0, 3);
	for (const href of hrefs) {
		// eslint-disable-next-line no-await-in-loop
		await warmChatPage(href);
	}
};

function refreshCachedChat() {
	window.dispatchEvent(new CustomEvent('chat:refresh'));
}

function bindChatNavigation(root, on) {
	const role = window.CHAT_CONFIG?.role || window.location.pathname.split('/')[1];
	on(root, 'click', (event) => {
		const link = event.target.closest('.cm-contact[href], .cm-switch a[href], .cm-back[href]');
		if (! link || link.getAttribute('href')?.startsWith('#')) return;
		if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
		const target = new URL(link.href, window.location.href);
		if (target.origin !== window.location.origin || target.pathname.split('/')[1] !== role) return;
		if (! target.pathname.startsWith(`/${role}/messages`) || /\.[a-z0-9]{2,5}$/i.test(target.pathname)) return;
		event.preventDefault();
		openChatPage(link.href);
	});

	on(root, 'pointerover', (event) => {
		const link = event.target.closest('.cm-contact[href]');
		if (! link || link.contains(event.relatedTarget) || ! window.matchMedia('(hover: hover) and (pointer: fine)').matches) return;
		const timer = setTimeout(() => warmChatPage(link.href), 100);
		hoverTimers.set(link, timer);
	});
	on(root, 'pointerout', (event) => {
		const link = event.target.closest('.cm-contact[href]');
		if (! link || link.contains(event.relatedTarget)) return;
		clearTimeout(hoverTimers.get(link));
		hoverTimers.delete(link);
	});
}

/* ---------- left conversation list (lecturer / supervisor / student tabs) ---------- */
function initList(root, on) {
	const side = root.querySelector('.cm-side');
	if (! side) return null;
	const L = window.CHAT_LIST || null;
	const box = side.querySelector('.cm-contacts');

	const short = (iso) => {
		if (! iso) return '';
		const d = new Date(iso); const now = new Date(); const y = new Date(); y.setDate(now.getDate() - 1);
		const same = (a, b) => a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
		if (same(d, now)) return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false });
		if (same(d, y)) return 'Yesterday';
		return d.toLocaleDateString('en-GB', { day: '2-digit', month: 'short' });
	};
	const paint = () => side.querySelectorAll('[data-iso]').forEach((e) => { e.textContent = short(e.dataset.iso); });
	paint();

	const search = side.querySelector('.cm-search input');
	if (search) on(search, 'input', () => {
		const q = search.value.trim().toLowerCase();
		side.querySelectorAll('.cm-contact').forEach((c) => { c.hidden = !! q && ! (c.dataset.name || '').toLowerCase().includes(q); });
	});

	const previewOf = (m) => {
		if (m.deleted) return 'This message was deleted';
		if (m.message) return m.message;
		if (m.type === 'image') return '📷 Photo';
		if (m.type === 'audio') return '🎤 Voice message';
		return `📎 ${m.attachment?.name || 'File'}`;
	};

	const bump = (c, m, countUnread) => {
		const pv = c.querySelector('.cm-pv'); if (pv) pv.textContent = (m._mine ? 'You: ' : '') + previewOf(m);
		const tm = c.querySelector('.cm-ct-time'); if (tm) { tm.dataset.iso = m.created_at_iso || new Date().toISOString(); tm.textContent = short(tm.dataset.iso); }
		if (m.conversation_id) {
			c.dataset.conversationId = m.conversation_id;
			if (L?.openBase) c.href = `${L.openBase}/${m.conversation_id}`;   // supervisor: first message creates the conversation
		}
		if (countUnread) {
			let b = c.querySelector('.cm-badge');
			if (! b) { b = document.createElement('span'); b.className = 'cm-badge'; b.textContent = '0'; c.querySelector('.cm-row2')?.appendChild(b); }
			b.textContent = String((parseInt(b.textContent, 10) || 0) + 1);
		}
		box?.prepend(c);
	};

	// someone wrote to me
	if (L?.channel && window.Echo) {
		window.Echo.private(L.channel).listen('MessageSent', (e) => {
			const m = e.message;
			if (! m || m.sender_type !== L.partnerType) return;
			window.CHAT_CACHE?.updateRealtime('MessageSent', e);
			const c = side.querySelector(`.cm-contact[data-student-id="${m.sender_id}"]`);
			if (! c) return;
			const open = String(m.conversation_id) === String(window.CHAT_CONFIG?.conversationId || '');
			bump(c, m, ! open);
		});
	}

	// I sent something in the open chat
	on(window, 'chat:bump', (e) => {
		const m = { ...e.detail, _mine: true };
		const c = side.querySelector(`.cm-contact[data-conversation-id="${m.conversation_id}"]`);
		if (c) bump(c, m, false);
	});

	return L?.channel && window.Echo ? L.channel : null;
}

function initChat(root, restoredSession = null) {
	if (! root) return () => {};

	const lifetime = new AbortController();
	const timers = new Set();
	const objectUrls = new Set();
	const on = (target, type, listener, options = {}) => {
		target.addEventListener(type, listener, { ...options, signal: lifetime.signal });
	};
	const later = (callback, delay) => {
		const timer = setTimeout(() => {
			timers.delete(timer);
			if (! lifetime.signal.aborted) callback();
		}, delay);
		timers.add(timer);
		return timer;
	};
	const createObjectUrl = (file) => {
		const url = URL.createObjectURL(file);
		objectUrls.add(url);
		return url;
	};
	const revokeObjectUrl = (url) => {
		if (! url || ! objectUrls.delete(url)) return;
		URL.revokeObjectURL(url);
	};
	let state = null;
	let config = null;
	let chatChannel = null;
	let listChannelName = null;
	let camStream = null;
	let readTimer = null;
	let toastTimer = null;

	const dispose = () => {
		if (lifetime.signal.aborted) return;
		lifetime.abort();
		timers.forEach(clearTimeout);
		timers.clear();
		clearTimeout(readTimer);
		clearTimeout(toastTimer);
		clearTimeout(state?.typingTimer);

		if (state?.rec) {
			const recording = state.rec;
			state.rec = null;
			clearInterval(recording.tick);
			recording.stream?.getTracks().forEach((track) => track.stop());
			if (recording.recorder.state !== 'inactive') recording.recorder.stop();
		}
		camStream?.getTracks().forEach((track) => track.stop());
		state?.tray.forEach((item) => revokeObjectUrl(item.url));
		objectUrls.forEach((url) => URL.revokeObjectURL(url));
		objectUrls.clear();

		if (window.Echo && config?.conversationId) {
			window.Echo.leave(`private-conversation.${config.conversationId}`);
		}
		if (window.Echo && listChannelName) window.Echo.leave(listChannelName);
	};

	listChannelName = initList(root, on);
	bindChatNavigation(root, on);
	config = window.CHAT_CONFIG;
	const data = window.CHAT_DATA;
	if (! config || ! data) {
		dispose.snapshot = () => null;
		activeNavigation = { dispose, html: document.documentElement.outerHTML };
		return dispose;
	}

	const me = { ...data.me, role: config.role, id: config.currentUserId };
	const urls = config.routes;
	const sessionKey = cacheKeyFor(config);
	const outboxKey = persistentChatKeyFor(config);
	let clarificationDraft = restoredSession?.clarificationDraft ?? data.clarificationDraft ?? null;
	const maxBytes = (data.maxMb || 10) * 1024 * 1024;
	const csrf = document.querySelector('meta[name="csrf-token"]')?.content || '';
	const touch = window.matchMedia('(pointer: coarse)').matches;

	const $ = (id) => document.getElementById(id);
	const list = $('cm-list'), form = $('cm-form'), input = $('cm-input');
	const sendBtn = $('cm-send'), micBtn = $('cm-mic'), tray = $('cm-tray');

	state = {
		msgs: new Map(),   // id(string) -> payload
		nodes: new Map(),  // id(string) -> element
		retry: new Map(restoredSession?.retries || []),  // tmp id -> args to resend
		sending: new Set(),
		autoRetrying: false,
		lastDay: null,
		tray: (restoredSession?.attachments || []).map((file) => ({
			file,
			url: file.type.startsWith('image/') ? createObjectUrl(file) : null,
		})),
		seq: 0,
		rec: null,
		typingTimer: null,
		lastWhisper: 0,
		online: false,
		activeAudio: null,
		hasOlder: restoredSession?.hasOlder ?? !! data.messagesHasMore,
		loadingOlder: false,
		loading: false,
		syncing: false,
		expired: false,
	};

	const isImg = (m) => m.type === 'image' || (m.attachment && (String(m.attachment.mime || '').startsWith('image/') || /\.(jpe?g|png|gif|webp|heic|heif)$/i.test(m.attachment.name || '')));
	const isMine = (m) => m.sender_type === me.type && Number(m.sender_id) === Number(me.id);
	const esc = (s) => String(s ?? '');
	const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html !== undefined) e.innerHTML = html; return e; };

	/* ---------- formatting ---------- */
	const fmtTime = (iso) => iso ? new Date(iso).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false }) : '';
	const dayKey = (iso) => { const d = iso ? new Date(iso) : new Date(); return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`; };
	const dayLabel = (iso) => {
		const d = iso ? new Date(iso) : new Date();
		const today = new Date(); const y = new Date(); y.setDate(today.getDate() - 1);
		const full = d.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
		if (dayKey(d.toISOString()) === dayKey(today.toISOString())) return `Today, ${full}`;
		if (dayKey(d.toISOString()) === dayKey(y.toISOString())) return `Yesterday, ${full}`;
		return full;
	};
	const fmtSize = (b) => { if (! b) return ''; const u = ['B', 'KB', 'MB']; let i = 0; let n = b; while (n >= 1024 && i < 2) { n /= 1024; i++; } return `${n.toFixed(i ? 1 : 0)} ${u[i]}`; };
	const fmtDur = (s) => { s = Math.max(0, Math.round(s || 0)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };

	const fileIcon = (name = '', mime = '') => {
		const ext = (name.split('.').pop() || '').toLowerCase();
		if (ext === 'pdf' || mime === 'application/pdf') return ['fa-file-pdf', '#dc2626'];
		if (['doc', 'docx'].includes(ext)) return ['fa-file-word', '#2563eb'];
		if (['xls', 'xlsx', 'csv'].includes(ext)) return ['fa-file-excel', '#16a34a'];
		if (['ppt', 'pptx'].includes(ext)) return ['fa-file-powerpoint', '#ea580c'];
		return ['fa-file-lines', '#64748b'];
	};

	const linkify = (text, parent) => {
		String(text).split(/(https?:\/\/[^\s<]+)/g).forEach((part, i) => {
			if (i % 2) {
				const a = el('a'); a.href = part; a.textContent = part; a.target = '_blank'; a.rel = 'noopener noreferrer';
				parent.appendChild(a);
			} else if (part) parent.appendChild(document.createTextNode(part));
		});
	};

	const toast = (msg) => {
		const t = $('cm-toast'); if (! t) return;
		t.textContent = msg; t.hidden = false;
		clearTimeout(toastTimer); toastTimer = later(() => { t.hidden = true; }, 3500);
	};
	if (chatOutboxRestoreFailed) {
		chatOutboxRestoreFailed = false;
		toast('Could not restore saved messages from this device. Check browser storage and reload.');
	}
	const expireActiveChat = (message) => {
		if (state.expired) return;
		state.expired = true;
		clearChatCache();
		if (outboxKey) {
			deleteChatOutbox(outboxKey).catch((error) => console.error('Could not clear this conversation outbox.', error));
		}
		state.msgs.clear();
		state.nodes.clear();
		state.retry.clear();
		state.tray.forEach((item) => revokeObjectUrl(item.url));
		state.tray = [];
		chatDrafts.delete(sessionKey);
		const main = root.querySelector('.cm-main');
		if (main) {
			const notice = document.createElement('div');
			notice.className = 'cm-access-expired';
			notice.setAttribute('role', 'alert');
			notice.textContent = message;
			main.replaceChildren(notice);
		}
		window.CHAT_CONFIG = null;
		window.CHAT_DATA = null;
		document.dispatchEvent(new CustomEvent('chat:conversation-changed'));
		dispose();
	};

	/* ---------- bubbles ---------- */
	const tickHTML = (m) => {
		if (m.failed) return '<i class="fa-solid fa-circle-exclamation cm-fail"></i>';
		if (m.pending) return '<i class="fa-regular fa-clock"></i>';
		if (m.read_at) return '<i class="fa-solid fa-check-double cm-read"></i>';
		return '<i class="fa-solid fa-check"></i>';
	};

	const buildBubble = createMessageItemRenderer({
		me,
		partner: data.partner,
		state,
		isImg,
		el,
		esc,
		fileIcon,
		fmtDur,
		fmtSize,
		linkify,
		fmtTime,
		tickHTML,
		openLightbox,
		toast,
	});

	const nearBottom = () => list.scrollHeight - list.scrollTop - list.clientHeight < 140;
	const scrollBottom = () => { list.scrollTop = list.scrollHeight; $('cm-newpill').hidden = true; };

	const ensureDay = (iso) => {
		const k = dayKey(iso);
		if (state.lastDay === k) return;
		state.lastDay = k;
		list.appendChild(daySeparator(iso));
	};
	const daySeparator = (iso) => el('div', 'cm-day', `<span>${dayLabel(iso)}</span>`);

	const addMessage = (m, { silent = false } = {}) => {
		if (state.loading) return;
		const id = String(m.message_id);
		if (state.msgs.has(id)) { patchMessage(m); return; }
		const stick = nearBottom() || isMine(m);
		$('cm-empty').hidden = true;
		ensureDay(m.created_at_iso);
		const node = buildBubble(m);
		list.appendChild(node);
		state.msgs.set(id, m); state.nodes.set(id, node);
		if (silent) return;
		if (stick) scrollBottom(); else $('cm-newpill').hidden = false;
	};

	const rebuild = (id) => {
		const m = state.msgs.get(id); const old = state.nodes.get(id);
		if (! m || ! old) return;
		const n = buildBubble(m); old.replaceWith(n); state.nodes.set(id, n);
	};

	const patchMessage = (m) => { const id = String(m.message_id); state.msgs.set(id, { ...state.msgs.get(id), ...m }); rebuild(id); };

	const rebuildDaySeparators = () => {
		list.querySelectorAll('.cm-day').forEach((separator) => separator.remove());
		let previousDay = null;
		list.querySelectorAll('.cm-row').forEach((row) => {
			const message = state.msgs.get(row.dataset.id);
			if (! message) return;
			const key = dayKey(message.created_at_iso);
			if (key !== previousDay) row.before(daySeparator(message.created_at_iso));
			previousDay = key;
		});
		state.lastDay = previousDay;
	};

	const prependMessages = (messages) => {
		const fragment = document.createDocumentFragment();
		messages.forEach((message) => {
			const id = String(message.message_id);
			if (state.msgs.has(id)) {
				patchMessage(message);
				return;
			}
			const node = buildBubble(message);
			fragment.appendChild(node);
			state.msgs.set(id, message);
			state.nodes.set(id, node);
		});

		const firstRow = list.querySelector('.cm-row');
		if (fragment.childNodes.length) list.insertBefore(fragment, firstRow);
		rebuildDaySeparators();
	};

	const setTicks = (id) => {
		const m = state.msgs.get(id);
		const n = state.nodes.get(id);
		const tick = n?.querySelector('.cm-tick');
		const delivery = n?.querySelector('.cm-delivery');
		if (tick && m) tick.innerHTML = tickHTML(m);
		if (delivery && m) delivery.textContent = m.read_at ? 'Seen' : 'Delivered';
	};

	/* ---------- network ---------- */
	const headers = () => {
		const h = { 'X-CSRF-TOKEN': csrf, 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'application/json' };
		const sid = window.Echo?.socketId?.(); if (sid) h['X-Socket-ID'] = sid;
		return h;
	};

	const xhrSend = (fd, onProgress, url = urls.store) => new Promise((resolve, reject) => {
		const x = new XMLHttpRequest();
		x.open('POST', url);
		Object.entries(headers()).forEach(([k, v]) => x.setRequestHeader(k, v));
		x.upload.onprogress = (e) => { if (e.lengthComputable) onProgress?.(e.loaded / e.total); };
		x.onload = () => {
			let body = {}; try { body = JSON.parse(x.responseText); } catch (_) {}
			if (x.status >= 200 && x.status < 300) resolve(body.message);
			else {
				const error = new Error(body.message || (x.status === 413 ? 'File is too large for the server.' : 'Could not send message.'));
				error.status = x.status;
				reject(error);
			}
		};
		x.onerror = () => reject(new Error('Network error. Check your connection.'));
		x.send(fd);
	});

	const updateSavedSend = (temporaryId, realMessage = null, failed = false) => {
		const saved = chatDrafts.get(sessionKey) || draftOnly(null);
		saved.retries = [...state.retry.entries()];
		saved.pendingMessages = (saved.pendingMessages || []).filter((message) => String(message.message_id) !== String(temporaryId));
		if (failed) saved.pendingMessages.push(state.msgs.get(String(temporaryId)));
		if (realMessage?.type === 'clarification') saved.clarificationDraft = null;
		setChatDraft(sessionKey, saved);
		const entry = chatCache.get(sessionKey);
		if (entry) {
			const messages = entry.session?.messages || [];
			entry.session = {
				...(entry.session || {}),
				messages: messages.filter((message) => String(message.message_id) !== String(temporaryId)),
			};
			if (realMessage && ! entry.session.messages.some((message) => String(message.message_id) === String(realMessage.message_id))) {
				entry.session.messages.push(realMessage);
			} else if (failed) {
				const failedMessage = state.msgs.get(String(temporaryId));
				if (failedMessage && ! entry.session.messages.some((message) => String(message.message_id) === String(temporaryId))) {
					entry.session.messages.push(failedMessage);
				}
			}
			entry.session.retries = saved.retries;
			if (realMessage?.type === 'clarification') entry.session.clarificationDraft = null;
			setChatCache(sessionKey, entry);
		}
		persistCurrentSnapshot({
			draft: saved.draft || '',
			attachments: saved.attachments || [],
			retries: saved.retries,
			messages: saved.pendingMessages || [],
		});
	};

	const sendMessage = async (args, tmpId = null) => {
		if (state.loading) return;
		const { text = '', file = null, voice = false, duration = 0, clarification = false } = args;
		const clientMessageId = clarification ? null : (args.clientMessageId || createClientMessageId());
		const retryArgs = clientMessageId ? { ...args, clientMessageId } : args;
		const id = tmpId || `tmp-${clientMessageId || ++state.seq}`;
		if (state.sending.has(id)) return;
		state.sending.add(id);
		const blobUrl = file ? createObjectUrl(file) : null;
		const kind = clarification ? 'clarification' : ! file ? 'text' : voice ? 'audio' : file.type.startsWith('image/') ? 'image' : 'file';
		const requestData = clarification && clarificationDraft
			? { ...clarificationDraft, entries: clarificationDraft.entries.map((entry) => ({ ...entry, status: 'open' })) }
			: null;

		const temp = {
			message_id: id, sender_type: me.type, sender_id: me.id, sender_name: me.name, type: kind, message: text,
			clarification: requestData,
			attachment: file ? { url: blobUrl, name: file.name, size: file.size, mime: file.type, duration } : null,
			created_at_iso: new Date().toISOString(), read_at: null, pending: true, failed: false,
		};

		if (tmpId) { state.msgs.set(id, temp); rebuild(id); } else addMessage(temp);
		state.retry.set(id, retryArgs);

		const fd = new FormData();
		if (text) fd.append('message', text);
		if (clientMessageId) fd.append('client_message_id', clientMessageId);
		if (file) { fd.append('attachment', file, file.name); if (voice) { fd.append('voice', '1'); fd.append('duration', String(Math.round(duration))); } }

		let locallySaved = false;
		try {
			if (! clarification) locallySaved = await persistCurrentSnapshot(snapshot());
			if (lifetime.signal.aborted || state.loading) {
				state.msgs.set(id, {
					...state.msgs.get(id),
					pending: false,
					failed: true,
					autoRetry: true,
					savedLocally: locallySaved,
				});
				updateSavedSend(id, null, true);
				if (blobUrl) URL.revokeObjectURL(blobUrl);
				return;
			}

			const real = await xhrSend(
				fd,
				(p) => { const bar = state.nodes.get(id)?.querySelector('.cm-prog i'); if (bar) bar.style.width = `${Math.round(p * 100)}%`; },
				clarification ? urls.clarification : urls.store,
			);
			if (lifetime.signal.aborted || state.loading) {
				state.msgs.delete(id);
				state.retry.delete(id);
				updateSavedSend(id, real);
				if (blobUrl) URL.revokeObjectURL(blobUrl);
				return;
			}
			const old = state.nodes.get(id);
			state.msgs.delete(id); state.nodes.delete(id); state.retry.delete(id);
			if (blobUrl) later(() => revokeObjectUrl(blobUrl), 5000);
			if (clarification) {
				clarificationDraft = null;
				$('cm-clarification-draft')?.remove();
				input.placeholder = 'Type your message...';
				$('cm-attach').hidden = false;
				refreshButtons();
			}

			const rid = String(real.message_id);
			if (state.msgs.has(rid)) { old?.remove(); syncSnapshot(); return; }   // the broadcast beat the HTTP response
			state.msgs.set(rid, real);
			const node = buildBubble(real);
			old ? old.replaceWith(node) : list.appendChild(node);
			state.nodes.set(rid, node);
			scrollBottom();
			syncSnapshot();
			window.dispatchEvent(new CustomEvent('chat:bump', { detail: real }));
		} catch (err) {
			if (lifetime.signal.aborted || state.loading) {
				state.msgs.set(id, {
					...state.msgs.get(id),
					pending: false,
					failed: true,
					autoRetry: true,
					savedLocally: locallySaved,
				});
				updateSavedSend(id, null, true);
				if (blobUrl) URL.revokeObjectURL(blobUrl);
				return;
			}
			if ([401, 403, 404, 419].includes(err.status)) {
				expireActiveChat('Your session expired or you no longer have access to this conversation. Sign in again to continue.');
				return;
			}
			const autoRetry = ! err.status || err.status === 408 || err.status === 429 || err.status >= 500;
			state.msgs.set(id, {
				...state.msgs.get(id),
				pending: false,
				failed: true,
				autoRetry,
				savedLocally: locallySaved,
			});
			locallySaved = (await syncSnapshot()) || locallySaved;
			state.msgs.set(id, { ...state.msgs.get(id), savedLocally: locallySaved });
			rebuild(id);
			toast(locallySaved
				? (autoRetry
					? 'Message saved on this device. It will retry when your connection is back.'
					: `${err.message} The message is saved on this device; tap Retry if appropriate.`)
				: `${err.message} It could not be saved on this device, so keep this page open.`);
		} finally {
			state.sending.delete(id);
		}
	};

	const retryFailedMessages = async () => {
		if (! navigator.onLine || state.loading || state.expired || state.autoRetrying) return;
		state.autoRetrying = true;
		try {
			for (const [id, args] of state.retry) {
				const message = state.msgs.get(String(id));
				if (args?.clarification || ! message?.failed || message.autoRetry === false) continue;
				// eslint-disable-next-line no-await-in-loop
				await sendMessage(args, String(id));
			}
		} finally {
			state.autoRetrying = false;
		}
	};

	on(list, 'click', (e) => {
		const b = e.target.closest('button[data-act]'); if (! b) return;
		const id = b.closest('.cm-row')?.dataset.id; if (! id) return;
		if (b.dataset.act === 'retry') sendMessage(state.retry.get(id), id);
		if (b.dataset.act === 'discard') {
			state.nodes.get(id)?.remove();
			state.nodes.delete(id);
			state.msgs.delete(id);
			state.retry.delete(id);
			syncSnapshot();
		}
	});

	const markRead = () => {
		if (state.loading || state.expired || ! config?.conversationId || document.hidden || document.visibilityState !== 'visible') return;
		clearTimeout(readTimer);
		readTimer = later(() => {
			if (lifetime.signal.aborted || state.expired || ! config?.conversationId || document.hidden || document.visibilityState !== 'visible') return;
			fetch(urls.read, { method: 'POST', headers: headers(), credentials: 'same-origin' })
				.then((response) => {
					if (response.status === 401 || response.status === 403 || response.status === 404 || response.status === 419 || response.redirected) {
						expireActiveChat('Your session expired or you no longer have access to this conversation. Sign in again to continue.');
						return;
					}
					if (response.ok && ! state.loading && Number(window.CHAT_CONFIG?.conversationId) === Number(config.conversationId)) {
						root.querySelector('.cm-contact.active .cm-badge')?.remove();
					}
				})
				.catch(() => {});
		}, 300);
	};

	const applyReadUpTo = (upTo, at) => {
		if (! upTo) return;
		state.msgs.forEach((m, id) => { if (isMine(m) && /^\d+$/.test(id) && Number(id) <= Number(upTo) && ! m.read_at) { m.read_at = at || new Date().toISOString(); setTicks(id); } });
	};

	const catchUp = async () => {
		if (state.syncing || state.loading || state.expired) return;
		state.syncing = true;
		const ids = [...state.msgs.keys()].filter((k) => /^\d+$/.test(k)).map(Number);
		let after = ids.length ? Math.max(...ids) : null;
		try {
			const refresh = async (statusIds, cursor) => {
				const query = new URLSearchParams();
				if (cursor !== null) query.set('after', String(cursor));
				statusIds.forEach((id) => query.append('ids[]', String(id)));
				const r = await fetch(`${urls.since}?${query.toString()}`, { headers: { Accept: 'application/json' }, credentials: 'same-origin' });
				if (lifetime.signal.aborted || state.loading) return;
				if (r.status === 401 || r.status === 403 || r.status === 404 || r.status === 419 || r.redirected) {
					expireActiveChat('Your session expired or you no longer have access to this conversation. Sign in again to continue.');
					return;
				}
				if (! r.ok) throw new Error('Unable to refresh this conversation. Please try again.');
				const d = await r.json();
				d.messages.forEach((m) => addMessage(m));
				(d.status_messages || []).forEach((m) => patchMessage(m));
				(d.removed_ids || []).forEach((id) => {
					const key = String(id);
					state.nodes.get(key)?.remove();
					state.nodes.delete(key);
					state.msgs.delete(key);
				});
				if (d.removed_ids?.length) rebuildDaySeparators();
				applyReadUpTo(d.my_read_up_to);
				return d;
			};

			let page = await refresh(ids.slice(0, 300), after);
			while (page?.has_more && page.messages?.length && ! lifetime.signal.aborted && ! state.loading) {
				after = Number(page.messages[page.messages.length - 1].message_id);
				page = await refresh([], after);
			}
			for (let offset = 300; offset < ids.length && ! lifetime.signal.aborted && ! state.loading; offset += 300) {
				// eslint-disable-next-line no-await-in-loop
				await refresh(ids.slice(offset, offset + 300), after);
			}
			if (lifetime.signal.aborted || state.loading) return;
			if (! state.expired) syncSnapshot();
			markRead();
		} catch (error) {
			if (! lifetime.signal.aborted && ! state.loading && error.message) toast(error.message);
		} finally {
			state.syncing = false;
		}
	};

	const loadOlder = async () => {
		if (state.loading || ! state.hasOlder || state.loadingOlder) return;
		const ids = [...state.msgs.keys()].filter((id) => /^\d+$/.test(id)).map(Number);
		if (! ids.length) return;

		state.loadingOlder = true;
		const scrollHeight = list.scrollHeight;
		const scrollTop = list.scrollTop;
		try {
			const oldestId = Math.min(...ids);
			const response = await fetch(`${urls.since}?before=${oldestId}`, {
				headers: headers(),
				credentials: 'same-origin',
			});
			if (lifetime.signal.aborted || state.loading) return;
			if (response.status === 401 || response.status === 403 || response.status === 404 || response.status === 419 || response.redirected) {
				expireActiveChat('Your session expired or you no longer have access to this conversation. Sign in again to continue.');
				return;
			}
			if (! response.ok) throw new Error('Unable to load earlier messages. Please try again.');

			const page = await response.json();
			if (lifetime.signal.aborted || state.loading) return;
			prependMessages(page.messages || []);
			state.hasOlder = !! page.has_more;
			list.scrollTop = scrollTop + (list.scrollHeight - scrollHeight);
			syncSnapshot();
		} catch (error) {
			if (lifetime.signal.aborted || state.loading) return;
			toast(error.message || 'Unable to load earlier messages. Please try again.');
		} finally {
			state.loadingOlder = false;
		}
	};

	/* ---------- realtime events ---------- */
	on(window, 'chat:message', (e) => {
		if (state.expired) return;
		const m = e.detail;
		if (Number(m.conversation_id) !== Number(config.conversationId)) return;
		addMessage(m);
		syncSnapshot();
		if (! isMine(m)) { setTyping(false); markRead(); }
	});
	on(window, 'chat:deleted', (e) => {
		if (state.expired) return;
		const id = String(e.detail.message_id); const m = state.msgs.get(id); if (! m) return;
		state.msgs.set(id, { ...m, deleted: true, attachment: null, message: null, type: 'text' }); rebuild(id);
		syncSnapshot();
	});
	on(window, 'chat:read', (e) => {
		if (state.expired) return;
		const r = e.detail; if (r.reader_type === me.type && Number(r.reader_id) === Number(me.id)) return;
		applyReadUpTo(r.up_to, r.read_at);
		syncSnapshot();
	});
	on(window, 'chat:presence', (e) => { if (! state.loading) { state.online = !! e.detail.online; paintStatus(); } });
	on(window, 'chat:reconnected', catchUp);
	on(window, 'chat:refresh', catchUp);

	const paintStatus = () => {
		if (state.loading) return;
		const s = $('cm-status'); const typing = $('cm-typing').hidden === false;
		s.classList.toggle('on', state.online);
		$('cm-status-text').textContent = typing ? 'typing…' : state.online ? 'Online' : 'Offline';
	};
	const setTyping = (on) => { if (state.loading) return; $('cm-typing').hidden = ! on; paintStatus(); };

	// typing indicator (Pusher client events: enable "Client events" in the Pusher app settings; harmless if disabled)
	try {
		chatChannel = window.Echo.private(`private-conversation.${config.conversationId}`);
		chatChannel.listenForWhisper('typing', () => { setTyping(true); clearTimeout(state.typingTimer); state.typingTimer = later(() => setTyping(false), 3500); });
		chatChannel.listen('ClarificationEntryUpdated', (event) => {
			state.msgs.forEach((message, id) => {
				if (message.type !== 'clarification' || !message.clarification) return;
				const entries = message.clarification.entries || [];
				if (!entries.some((entry) => Number(entry.entry_id) === Number(event.entry_id))) return;
				const status = event.statuses?.[message.message_id];
				if (!status) return;
				patchMessage({
					...message,
					clarification: {
						...message.clarification,
						entries: entries.map((entry) => Number(entry.entry_id) === Number(event.entry_id)
							? { ...entry, status }
							: entry),
					},
				});
			});
			syncSnapshot();
		});
	} catch (_) {}
	const whisperTyping = () => {
		if (! chatChannel || Date.now() - state.lastWhisper < 2500) return;
		state.lastWhisper = Date.now();
		try { chatChannel.whisper('typing', { role: me.role }); } catch (_) {}
	};

	/* ---------- composer ---------- */
	const autosize = () => { input.style.height = 'auto'; input.style.height = `${Math.min(input.scrollHeight, 140)}px`; };
	const refreshButtons = () => {
		const hasContent = !! clarificationDraft || input.value.trim().length > 0 || state.tray.length > 0;
		sendBtn.hidden = ! hasContent;
		micBtn.hidden = hasContent || ! (navigator.mediaDevices?.getUserMedia && window.MediaRecorder);
	};

	let draftSaveTimer = null;
	on(input, 'input', () => {
		autosize();
		refreshButtons();
		if (input.value.trim()) whisperTyping();
		clearTimeout(draftSaveTimer);
		draftSaveTimer = later(syncSnapshot, 250);
	});
	on(input, 'keydown', (e) => { if (e.key === 'Enter' && ! e.shiftKey && ! touch) { e.preventDefault(); form.requestSubmit(); } });

	if (typeof data.draft === 'string' && data.draft.trim()) {
		input.value = data.draft;
		autosize();
		refreshButtons();
	}
	if (typeof restoredSession?.draft === 'string') {
		input.value = restoredSession.draft;
		autosize();
		refreshButtons();
	}

	on(form, 'submit', async (e) => {
		e.preventDefault();
		if (state.loading) return;
		const text = input.value.trim();
		const files = state.tray.slice();
		state.tray = [];
		if (! text && ! files.length && ! clarificationDraft) return;
		input.value = ''; autosize(); renderTray(); refreshButtons(); input.focus();

		if (clarificationDraft) {
			if (form.dataset.clarificationSending === '1') return;
			form.dataset.clarificationSending = '1';
			sendBtn.disabled = true;
			sendMessage({ text, clarification: true }).finally(() => {
				delete form.dataset.clarificationSending;
				sendBtn.disabled = false;
				refreshButtons();
			});
			return;
		}
		if (! files.length) return sendMessage({ text });
		for (let i = 0; i < files.length; i++) {
			state.tray = files.slice(i + 1);
			renderTray();
			refreshButtons();
			// eslint-disable-next-line no-await-in-loop
			await sendMessage({ text: i === 0 ? text : '', file: files[i].file });
		}
	});

	/* attachments */
	const prepImage = async (file) => {
		if (! file.type.startsWith('image/') || file.type === 'image/gif' || file.size < 600 * 1024) return file;
		try {
			const bmp = await createImageBitmap(file);
			const s = Math.min(1, 1600 / Math.max(bmp.width, bmp.height));
			const c = document.createElement('canvas'); c.width = Math.round(bmp.width * s); c.height = Math.round(bmp.height * s);
			c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
			const blob = await new Promise((r) => c.toBlob(r, 'image/jpeg', 0.82));
			if (! blob || blob.size >= file.size) return file;
			return new File([blob], `${file.name.replace(/\.\w+$/, '')}.jpg`, { type: 'image/jpeg' });
		} catch (_) { return file; }
	};

	const addToTray = async (fileList) => {
		if (state.loading) return;
		for (const f of Array.from(fileList)) {
			const file = await prepImage(f);
			if (file.size > maxBytes) {
				if (! lifetime.signal.aborted) toast(`${f.name} is larger than ${data.maxMb} MB.`);
				continue;
			}
			if (lifetime.signal.aborted || state.loading) {
				const saved = chatDrafts.get(sessionKey) || draftOnly(null);
				saved.attachments.push(file);
				setChatDraft(sessionKey, saved);
				const entry = chatCache.get(sessionKey);
				if (entry) {
					entry.session = { ...(entry.session || {}), ...saved };
					setChatCache(sessionKey, entry);
				}
				continue;
			}
			state.tray.push({ file, url: file.type.startsWith('image/') ? createObjectUrl(file) : null });
		}
		if (state.loading) return;
		renderTray(); refreshButtons(); syncSnapshot();
	};

	function renderTray() {
		tray.innerHTML = '';
		tray.hidden = state.tray.length === 0;
		state.tray.forEach((t, i) => {
			const chip = el('div', 'cm-chip');
			if (t.url) chip.innerHTML = `<img src="${t.url}" alt="">`;
			else { const [ic, color] = fileIcon(t.file.name, t.file.type); chip.innerHTML = `<span class="cm-chip-ic"><i class="fa-solid ${ic}" style="color:${color}"></i></span>`; }
			const info = el('div', 'cm-chip-info'); const n = el('b'); n.textContent = t.file.name; info.append(n, el('small', '', fmtSize(t.file.size)));
			const x = el('button', 'cm-chip-x', '<i class="fa-solid fa-xmark"></i>'); x.type = 'button'; x.setAttribute('aria-label', 'Remove');
			on(x, 'click', () => {
				revokeObjectUrl(t.url);
				state.tray.splice(i, 1);
				renderTray();
				refreshButtons();
				syncSnapshot();
			});
			chip.append(info, x); tray.appendChild(chip);
		});
	}

	const menu = $('cm-menu');
	const closeMenus = () => { menu.hidden = true; $('cm-emoji').hidden = true; };
	on($('cm-attach'), 'click', (e) => { e.stopPropagation(); const open = menu.hidden; closeMenus(); menu.hidden = ! open; });
	on($('cm-emoji-btn'), 'click', (e) => { e.stopPropagation(); const open = $('cm-emoji').hidden; closeMenus(); $('cm-emoji').hidden = ! open; });
	on(document, 'click', (e) => { if (! e.target.closest('.cm-menu, .cm-emoji, #cm-attach, #cm-emoji-btn')) closeMenus(); });

	const emojiBox = $('cm-emoji');
	EMOJIS.forEach((em) => { const b = el('button', '', em); b.type = 'button'; on(b, 'click', () => { const s = input.selectionStart ?? input.value.length; input.setRangeText(em, s, input.selectionEnd ?? s, 'end'); input.dispatchEvent(new Event('input')); input.focus(); }); emojiBox.appendChild(b); });

	on($('cm-pick-doc'), 'click', () => { closeMenus(); $('cm-in-doc').click(); });
	on($('cm-pick-photo'), 'click', () => { closeMenus(); $('cm-in-photo').click(); });
	on($('cm-pick-cam'), 'click', () => { closeMenus(); if (touch) $('cm-in-cam').click(); else openWebcam(); });
	['cm-in-doc', 'cm-in-photo', 'cm-in-cam'].forEach((id) => on($(id), 'change', (e) => { addToTray(e.target.files); e.target.value = ''; }));

	// drag & drop and paste (desktop)
	['dragover', 'dragenter'].forEach((ev) => on(root, ev, (e) => { if (e.dataTransfer?.types?.includes('Files')) { e.preventDefault(); root.classList.add('cm-drop'); } }));
	['dragleave', 'drop'].forEach((ev) => on(root, ev, () => root.classList.remove('cm-drop')));
	on(root, 'drop', (e) => { if (e.dataTransfer?.files?.length) { e.preventDefault(); addToTray(e.dataTransfer.files); } });
	on(input, 'paste', (e) => { const fs = Array.from(e.clipboardData?.files || []); if (fs.length) { e.preventDefault(); addToTray(fs); } });

	/* webcam (desktop camera) */
	async function openWebcam() {
		if (! navigator.mediaDevices?.getUserMedia) return toast('Camera is not available on this device.');
		try {
			camStream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' } });
			if (lifetime.signal.aborted) {
				camStream.getTracks().forEach((track) => track.stop());
				camStream = null;
				return;
			}
			$('cm-cam-video').srcObject = camStream; $('cm-cam').hidden = false;
		} catch (_) { toast('Camera permission was denied.'); }
	}
	const closeWebcam = () => { camStream?.getTracks().forEach((t) => t.stop()); camStream = null; $('cm-cam').hidden = true; };
	on($('cm-cam-close'), 'click', closeWebcam);
	on($('cm-cam-snap'), 'click', () => {
		const v = $('cm-cam-video'); const c = document.createElement('canvas'); c.width = v.videoWidth; c.height = v.videoHeight;
		c.getContext('2d').drawImage(v, 0, 0);
		c.toBlob((b) => { if (b) addToTray([new File([b], `photo-${Date.now()}.jpg`, { type: 'image/jpeg' })]); closeWebcam(); }, 'image/jpeg', 0.85);
	});

	/* voice notes */
	const recBar = $('cm-rec');
	const stopTimer = () => { clearInterval(state.rec?.tick); };
	const endRec = (send) => {
		const r = state.rec; if (! r) return;
		r.send = send; stopTimer();
		if (r.recorder.state !== 'inactive') r.recorder.stop();
		recBar.hidden = true; form.hidden = false;
	};

	on(micBtn, 'click', async () => {
		let stream;
		try { stream = await navigator.mediaDevices.getUserMedia({ audio: true }); } catch (_) { return toast('Microphone permission was denied.'); }
		if (lifetime.signal.aborted) {
			stream.getTracks().forEach((track) => track.stop());
			return;
		}
		const mime = ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4', 'audio/ogg;codecs=opus'].find((t) => MediaRecorder.isTypeSupported(t)) || '';
		const recorder = new MediaRecorder(stream, mime ? { mimeType: mime } : undefined);
		const chunks = []; const started = Date.now();
		state.rec = { recorder, stream, send: false, tick: null };

		recorder.ondataavailable = (e) => { if (e.data.size) chunks.push(e.data); };
		recorder.onstop = () => {
			stream.getTracks().forEach((t) => t.stop());
			const send = state.rec?.send; state.rec = null;
			if (! send || ! chunks.length) return;
			const type = recorder.mimeType || mime || 'audio/webm';
			const ext = type.includes('mp4') ? 'm4a' : type.includes('ogg') ? 'ogg' : 'webm';
			const file = new File([new Blob(chunks, { type })], `voice-note.${ext}`, { type });
			if (file.size > maxBytes) return toast('Voice note is too long.');
			sendMessage({ file, voice: true, duration: (Date.now() - started) / 1000 });
		};

		recorder.start();
		form.hidden = true; recBar.hidden = false; $('cm-rec-time').textContent = '0:00';
		state.rec.tick = setInterval(() => {
			const s = (Date.now() - started) / 1000;
			$('cm-rec-time').textContent = fmtDur(s);
			if (s >= 300) endRec(true);   // 5 minute cap
		}, 250);
	});
	on($('cm-rec-cancel'), 'click', () => endRec(false));
	on($('cm-rec-send'), 'click', () => endRec(true));

	/* ---------- delete sheet (reuses your existing endpoints) ---------- */
	const sheet = $('cm-sheet'); let activeId = null; let confirming = false;
	const everyoneBtn = $('cm-del-everyone');
	function openSheet(id) {
		const m = state.msgs.get(id); if (! m) return;
		activeId = id; confirming = false;
		everyoneBtn.hidden = ! (isMine(m) && ! m.deleted);
		everyoneBtn.textContent = 'Delete for everyone';
		sheet.hidden = false;
	}
	const closeSheet = () => { sheet.hidden = true; activeId = null; };
	const postDelete = (kind) => fetch(`${urls.deleteBase}/${activeId}/${kind}`, { method: 'POST', headers: { ...headers(), 'Content-Type': 'application/json' }, body: '{}', credentials: 'same-origin' });
	on($('cm-del-cancel'), 'click', closeSheet);
	on(sheet, 'click', (e) => { if (e.target === sheet) closeSheet(); });
	on($('cm-del-me'), 'click', async () => {
		const id = activeId; const r = await postDelete('delete-for-me');
		if (r.ok) {
			state.nodes.get(id)?.remove();
			state.nodes.delete(id);
			state.msgs.delete(id);
			rebuildDaySeparators();
			syncSnapshot();
		} else toast('Could not delete.');
		closeSheet();
	});
	on(everyoneBtn, 'click', async () => {
		if (! confirming) { confirming = true; everyoneBtn.textContent = 'Tap again to confirm'; return; }
		const id = activeId; const r = await postDelete('delete-for-everyone');
		if (r.ok) {
			const m = state.msgs.get(id);
			state.msgs.set(id, { ...m, deleted: true, attachment: null, message: null, type: 'text' });
			rebuild(id);
			syncSnapshot();
		} else toast('Could not delete.');
		closeSheet();
	});

	/* ---------- lightbox ---------- */
	function openLightbox(a) { $('cm-lb-img').src = a.url; $('cm-lb-open').href = a.url; $('cm-lb').hidden = false; }
	const closeLb = () => { $('cm-lb').hidden = true; $('cm-lb-img').src = ''; };
	on($('cm-lb-close'), 'click', closeLb);
	on($('cm-lb'), 'click', (e) => { if (e.target.id === 'cm-lb') closeLb(); });
	on(document, 'keydown', (e) => { if (e.key === 'Escape') { closeLb(); closeSheet(); closeMenus(); } });

	/* ---------- layout / PWA behaviour ---------- */
	if (window.visualViewport) on(window.visualViewport, 'resize', () => { if (nearBottom()) scrollBottom(); });

	const net = () => { $('cm-offline').hidden = navigator.onLine; };
	on(window, 'offline', net);
	on(window, 'online', () => { net(); catchUp(); retryFailedMessages(); });

	on(document, 'visibilitychange', () => { if (! document.hidden) { catchUp(); markRead(); } });
	on(window, 'focus', markRead);
	on(list, 'scroll', () => {
		if (list.scrollTop < 80) loadOlder();
		if (nearBottom()) $('cm-newpill').hidden = true;
	});
	on($('cm-newpill'), 'click', scrollBottom);

	/* ---------- boot ---------- */
	(restoredSession?.messages || data.messages || []).forEach((message) => {
		const retryArgs = state.retry.get(String(message.message_id));
		const restoredMessage = retryArgs?.file && message.attachment
			? { ...message, attachment: { ...message.attachment, url: createObjectUrl(retryArgs.file) } }
			: message;
		addMessage(restoredMessage, { silent: true });
	});
	$('cm-empty').hidden = state.msgs.size > 0;
	net(); renderTray(); refreshButtons();
	if (typeof restoredSession?.scrollTop === 'number') {
		list.scrollTop = restoredSession.scrollTop;
	} else {
		scrollBottom();
		later(scrollBottom, 300);
	}
	markRead();
	if (config.conversationId) later(catchUp, 0);

	const snapshot = () => ({
		messages: [...state.msgs.values()],
		hasOlder: state.hasOlder,
		scrollTop: list.scrollTop,
		draft: input.value,
		attachments: state.tray.map((item) => item.file),
		clarificationDraft,
		retries: [...state.retry.entries()],
	});
	let outboxWarningShown = false;
	const persistCurrentSnapshot = (current = snapshot()) => {
		if (! outboxKey || state.expired || chatOutboxLoggingOut) return Promise.resolve(false);
		return writeChatOutbox(outboxKey, current).then(
			() => true,
			(error) => {
				console.error('Could not save the chat outbox on this device.', error);
				if (! outboxWarningShown) {
					outboxWarningShown = true;
					toast('Could not save unsent messages on this device. They may be lost if you refresh.');
				}
				return false;
			},
		);
	};
	const syncSnapshot = () => {
		if (state.loading) return Promise.resolve(false);
		const key = cacheKeyFor(config);
		if (! key) return Promise.resolve(false);
		const current = snapshot();
		setChatDraft(key, draftOnly(current));
		const entry = chatCache.get(key);
		if (entry) {
			entry.session = current;
			setChatCache(key, entry);
		}
		return persistCurrentSnapshot(current);
	};
	dispose.snapshot = snapshot;
	dispose.isRecording = () => !! state?.rec;
	dispose.stopRecording = () => { if (state?.rec) endRec(false); };
	dispose.refresh = catchUp;
	dispose.retryPending = retryFailedMessages;
	activeNavigation = {
		dispose,
		html: document.documentElement.outerHTML,
		isRecording: dispose.isRecording,
		stopRecording: dispose.stopRecording,
		isLoading: () => !! state?.loading,
		setLoading: (loading) => { if (state) state.loading = loading; },
	};
	if (navigator.onLine) later(retryFailedMessages, 250);
	window.CHAT_CACHE = {
		clear: clearChatCache,
		updateRealtime,
	};
	syncIdleCacheChannels();
	return dispose;
}

let activeRoot = null;
let disposeActiveChat = null;

const boot = (restoredSession = null) => {
	const root = document.getElementById('cm-root');
	if (! root) {
		disposeActiveChat?.();
		disposeActiveChat = null;
		activeRoot = null;
		syncIdleCacheChannels();
		return;
	}
	if (root === activeRoot) return;
	const outboxKey = persistentChatKeyFor(window.CHAT_CONFIG);
	const currentOutboxKey = outboxKey || '';
	if (root.dataset.chatOutboxKey !== currentOutboxKey) {
		root.dataset.chatOutboxKey = currentOutboxKey;
		delete root.dataset.chatOutboxHydrated;
		delete root.dataset.chatOutboxHydrating;
	}
	if (! restoredSession && outboxKey && root.dataset.chatOutboxHydrated !== '1') {
		if (root.dataset.chatOutboxHydrating === '1') return;
		root.dataset.chatOutboxHydrating = '1';
		readChatOutbox(outboxKey).then((record) => {
			if (document.getElementById('cm-root') !== root) return;
			delete root.dataset.chatOutboxHydrating;
			root.dataset.chatOutboxHydrated = '1';
			boot(record ? restoreOutboxSession(window.CHAT_DATA, record) : null);
		}).catch((error) => {
			if (document.getElementById('cm-root') !== root) return;
			delete root.dataset.chatOutboxHydrating;
			root.dataset.chatOutboxHydrated = '1';
			chatOutboxRestoreFailed = true;
			console.error('Could not restore the chat outbox from this device.', error);
			boot();
		});
		return;
	}
	root.dataset.chatOutboxHydrated = '1';
	disposeActiveChat?.();
	activeRoot = root;
	disposeActiveChat = root ? initChat(root, restoredSession) : null;
	lastChatUrl = window.location.href;

	const config = window.CHAT_CONFIG;
	const key = cacheKeyFor(config);
	if (key && activeNavigation) {
		const html = document.documentElement.outerHTML;
		const session = disposeActiveChat.snapshot?.() || null;
		activeNavigation.html = html;
		setChatDraft(key, draftOnly(session));
		setChatCache(key, {
			html,
			finalUrl: window.location.href,
			session,
			role: config.role,
			conversationId: Number(config.conversationId),
			currentUserType: window.CHAT_DATA?.me?.type,
			currentUserId: Number(config.currentUserId),
		});
		chatCacheAliases.set(window.location.href, key);
	}
	if (! preloadStarted) setTimeout(startRecentPreloads, 400);
};

const scheduleBoot = () => setTimeout(boot, 0);
document.addEventListener('livewire:navigating', () => {
	saveActiveSnapshot();
	disposeActiveChat?.();
	disposeActiveChat = null;
	activeRoot = null;
	activeNavigation = null;
	preloadStarted = false;
});
document.addEventListener('livewire:navigated', scheduleBoot);
window.addEventListener('popstate', () => {
	const root = document.getElementById('cm-root');
	const role = window.CHAT_CONFIG?.role || new URL(lastChatUrl, window.location.href).pathname.split('/')[1];
	if (! root || ! new URL(window.location.href).pathname.startsWith(`/${role}/messages`)) return;
	openChatPage(window.location.href, { push: false, fromHistory: true });
});
document.addEventListener('click', (event) => {
	const link = event.target.closest('a[href]');
	if (link && /\/logout(?:\/|$)/.test(new URL(link.href, window.location.href).pathname)) {
		event.preventDefault();
		chatOutboxLoggingOut = true;
		clearChatCache();
		const destination = link.href;
		clearPersistentChatOutbox().then(
			() => window.location.assign(destination),
			(error) => {
				console.error('Could not clear the chat outbox during logout.', error);
				window.location.assign(destination);
			},
		);
	}
}, true);
document.addEventListener('submit', (event) => {
	const form = event.target.closest('form[action]');
	if (! form || ! /\/logout(?:\/|$)/.test(new URL(form.action, window.location.href).pathname)) return;
	event.preventDefault();
	chatOutboxLoggingOut = true;
	clearChatCache();
	clearPersistentChatOutbox().then(
		() => form.submit(),
		(error) => {
			console.error('Could not clear the chat outbox during logout.', error);
			form.submit();
		},
	);
}, true);
window.addEventListener('pagehide', () => {
	if (! chatOutboxLoggingOut) saveActiveSnapshot();
	clearChatCache();
});
window.CHAT_CACHE = { clear: clearChatCache, updateRealtime };
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', scheduleBoot, { once: true });
else scheduleBoot();
