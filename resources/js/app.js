import './async-forms';
import Echo from 'laravel-echo';
import Pusher from 'pusher-js';
import './chat';
import './student-dashboard.js';

let attachmentCarouselModule = null;

const loadAttachmentCarouselWhenPresent = () => {
	const selector = '[data-attachment-carousel], [data-logbook-image-popup]';
	const inDocument = document.querySelector(selector);
	const inTemplate = Array.from(document.querySelectorAll('template')).some((template) =>
		template.content.querySelector(selector)
	);

	if (!attachmentCarouselModule && (inDocument || inTemplate)) {
		attachmentCarouselModule = import('./attachment-carousel.js');
	}
};

loadAttachmentCarouselWhenPresent();
document.addEventListener('livewire:navigated', loadAttachmentCarouselWhenPresent);

if ('serviceWorker' in navigator) {
	window.addEventListener('load', () => {
		navigator.serviceWorker.register('/service-worker.js').catch(() => {});
	});
}

let deferredPwaInstallPrompt = null;

const pwaInstallButton = document.getElementById('pwa-install-btn');
const iPhoneOrIPad = /iPad|iPhone|iPod/.test(navigator.userAgent)
	|| (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

if (pwaInstallButton) {
	if (iPhoneOrIPad && !window.matchMedia('(display-mode: standalone)').matches) {
		pwaInstallButton.hidden = false;
	}
}

window.addEventListener('beforeinstallprompt', (event) => {
	event.preventDefault();
	deferredPwaInstallPrompt = event;

	const installButton = document.getElementById('pwa-install-btn');
	if (installButton) installButton.hidden = false;
});

window.addEventListener('appinstalled', () => {
	deferredPwaInstallPrompt = null;
	const installButton = document.getElementById('pwa-install-btn');
	if (installButton) installButton.hidden = true;
});

document.addEventListener('click', async (event) => {
	const installButton = event.target.closest ? event.target.closest('#pwa-install-btn') : null;
	if (!installButton) return;

	if (!deferredPwaInstallPrompt) {
		if (window.matchMedia('(display-mode: standalone)').matches) return;
		if (iPhoneOrIPad) {
			window.alert('Tap the Share button in Safari, then choose Add to Home Screen.');
			return;
		}
		window.alert('Open your browser menu and choose Add to Home Screen or Install app.');
		return;
	}

	deferredPwaInstallPrompt.prompt();
	await deferredPwaInstallPrompt.userChoice.catch(() => null);
	deferredPwaInstallPrompt = null;
	installButton.hidden = true;
});

window.Pusher = Pusher;

window.Echo = new Echo({
	broadcaster: 'pusher',
	key: import.meta.env.VITE_PUSHER_APP_KEY,
	cluster: import.meta.env.VITE_PUSHER_APP_CLUSTER,
	forceTLS: true,
	authEndpoint: '/broadcasting/auth',
	auth: {
		headers: {
			'X-CSRF-TOKEN': document.querySelector('meta[name="csrf-token"]')?.getAttribute('content') || ''
		}
	}
});

/*
 * Realtime glue. This file only subscribes to Pusher and re-emits browser events.
 * All chat rendering lives in chat.js (listens to: chat:message, chat:deleted, chat:read, chat:presence, chat:reconnected).
 */
const emit = (name, detail) => window.dispatchEvent(new CustomEvent(name, { detail }));

const isCurrentUserMember = (member) => {
	const config = window.CHAT_CONFIG ?? null;
	if (! config || ! member) return false;
	return config.role === member.role && Number(config.currentUserId) === Number(member.id);
};

const getOtherParticipantRole = () => {
	const config = window.CHAT_CONFIG ?? null;
	if (config?.partnerRole) return config.partnerRole;
	if (! config) return null;
	return config.role === 'student' ? 'lecturer' : 'student';
};

const otherParticipantIsOnline = (members) => {
	const otherRole = getOtherParticipantRole();
	if (! otherRole || ! Array.isArray(members)) return false;
	return members.some((member) => ! isCurrentUserMember(member) && member.role === otherRole);
};

let realtimeCleanup = null;
let realtimeConversationId = null;

const leaveRealtimeChannels = () => {
	if (realtimeCleanup) realtimeCleanup();
	realtimeCleanup = null;
	realtimeConversationId = null;
};

const initRealtimeChannels = () => {
	const id = window.CHAT_CONFIG?.conversationId ?? null;
	if (! id) {
		leaveRealtimeChannels();
		return;
	}
	if (realtimeConversationId === String(id) && realtimeCleanup) return;
	leaveRealtimeChannels();

	const channel = window.Echo.private(`private-conversation.${id}`);

	channel.listen('MessageSent', (e) => emit('chat:message', e.message));
	channel.listen('MessageDeleted', (e) => emit('chat:deleted', e.message));
	channel.listen('MessagesRead', (e) => emit('chat:read', e.read));

	window.Echo.join(`presence-conversation.${id}`)
		.here((members) => emit('chat:presence', { online: otherParticipantIsOnline(members) }))
		.joining((member) => {
			if (! isCurrentUserMember(member) && member.role === getOtherParticipantRole()) emit('chat:presence', { online: true });
		})
		.leaving((member) => {
			if (! isCurrentUserMember(member) && member.role === getOtherParticipantRole()) emit('chat:presence', { online: false });
		});

	// A PWA that was in the background loses its socket and can miss events:
	// when the connection comes back, ask the server for what we missed.
	const connection = window.Echo.connector?.pusher?.connection;
	let firstConnection = true;
	const handleConnected = () => {
		if (firstConnection) { firstConnection = false; return; }
		emit('chat:reconnected');
	};
	const handleStateChange = (s) => emit('chat:connection', { state: s.current });
	if (connection) {
		connection.bind('connected', handleConnected);
		connection.bind('state_change', handleStateChange);
	}

	realtimeConversationId = String(id);
	realtimeCleanup = () => {
		if (connection) {
			connection.unbind('connected', handleConnected);
			connection.unbind('state_change', handleStateChange);
		}
		window.Echo.leave(`private-conversation.${id}`);
		window.Echo.leave(`presence-conversation.${id}`);
	};
};

const syncDashboardShell = () => {
	const path = window.location.pathname.replace(/^\/+/, '');
	const isFocus = /^(student|lecturer|supervisor)\/messages(?:\/|$)/.test(path);
	document.documentElement.dataset.layout = isFocus ? 'focus' : 'standard';
	const headerTitle = document.querySelector('.dashboard-header-title');
	if (headerTitle) {
		headerTitle.toggleAttribute('inert', isFocus);
		headerTitle.setAttribute('aria-hidden', String(isFocus));
	}

	const links = Array.from(document.querySelectorAll('#sidebar-nav a[data-route-matches]'));
	let activeLink = null;
	links.forEach((link) => {
		const matches = (link.dataset.routeMatches || '').split('|').filter(Boolean);
		const isCurrent = matches.some((pattern) => {
			const expression = `^${pattern.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*')}$`;
			return new RegExp(expression).test(path);
		});
		const label = link.querySelector('.messages-nav-label')?.textContent.trim() || '';
		link.dataset.current = String(isCurrent);
		if (isFocus) link.title = label;
		else link.removeAttribute('title');
		if (isCurrent) {
			link.setAttribute('aria-current', 'page');
			activeLink = link;
		} else {
			link.removeAttribute('aria-current');
		}
	});

	const title = document.getElementById('page-title');
	if (title) {
		const activeLabel = activeLink?.querySelector('.messages-nav-label')?.textContent.trim();
		title.textContent = activeLabel || (path.endsWith('/notifications') ? 'Notifications' : 'Dashboard');
	}
};

let navigationPending = false;

const animatePageContent = () => {
	const content = document.getElementById('page-content');
	if (! content) return;

	content.classList.remove('page-content-enter');
	void content.offsetWidth;
	content.classList.add('page-content-enter');
	content.addEventListener('animationend', () => {
		content.classList.remove('page-content-enter');
	}, { once: true });
};

document.addEventListener('livewire:navigate', () => {
	navigationPending = true;
});

document.addEventListener('livewire:navigating', () => {
	leaveRealtimeChannels();
	delete window.CHAT_CONFIG;
	delete window.CHAT_DATA;
	delete window.CHAT_LIST;
});
document.addEventListener('livewire:navigated', () => {
	const shouldAnimate = navigationPending;
	navigationPending = false;

	requestAnimationFrame(() => {
		syncDashboardShell();
		if (shouldAnimate) animatePageContent();
		initRealtimeChannels();
		document.dispatchEvent(new CustomEvent('page:loaded', {
			detail: { url: window.location.href, source: 'livewire' }
		}));
	});
});
document.addEventListener('chat:conversation-changed', initRealtimeChannels);
syncDashboardShell();

if (document.readyState === 'loading') {
	document.addEventListener('DOMContentLoaded', initRealtimeChannels, { once: true });
} else {
	initRealtimeChannels();
}
