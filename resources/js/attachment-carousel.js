function updateStackCarousel(carousel, current) {
    var slides = Array.prototype.slice.call(carousel.querySelectorAll('[data-carousel-slide]'));
    var count = slides.length;
    if (count < 2) return;

    current = (current + count) % count;
    carousel.dataset.carouselCurrentIndex = current;

    slides.forEach(function (slide, index) {
        var offset = (index - current + count) % count;
        var position = offset === 0
            ? 'top'
            : (offset === 1 ? 'right' : (offset === count - 1 ? 'left' : 'hidden'));

        slide.dataset.carouselPosition = position;
        slide.dataset.carouselCurrent = offset === 0 ? 'true' : 'false';
        slide.setAttribute('aria-hidden', position === 'hidden' ? 'true' : 'false');
    });

    var counter = carousel.querySelector('[data-carousel-count]');
    if (counter) counter.textContent = (current + 1) + ' / ' + count;
}

var activeLogbookImagePopup = null;

function renderLogbookImagePopup(direction) {
    if (!activeLogbookImagePopup) return;

    var dialog = document.querySelector('[data-logbook-image-dialog]');
    var image = dialog && dialog.querySelector('[data-logbook-image-dialog-image]');
    if (!dialog || !image) return;

    var currentImage = activeLogbookImagePopup.images[activeLogbookImagePopup.index];
    image.classList.remove('logbook-image-enter-next', 'logbook-image-enter-previous');

    if (direction) {
        var animationClass = direction > 0
            ? 'logbook-image-enter-next'
            : 'logbook-image-enter-previous';
        image.addEventListener('load', function () {
            image.classList.add(animationClass);
            image.addEventListener('animationend', function () {
                image.classList.remove(animationClass);
            }, { once: true });
        }, { once: true });
    }

    image.src = currentImage.src;
    image.alt = currentImage.alt;

    var caption = dialog.querySelector('[data-logbook-image-dialog-caption]');
    if (caption) caption.textContent = currentImage.alt || 'Image preview';

    var count = dialog.querySelector('[data-logbook-image-dialog-count]');
    if (count) {
        count.textContent = (activeLogbookImagePopup.index + 1) + ' / ' + activeLogbookImagePopup.images.length;
        count.hidden = activeLogbookImagePopup.images.length < 2;
    }

    Array.prototype.forEach.call(dialog.querySelectorAll('[data-logbook-image-step]'), function (button) {
        button.hidden = activeLogbookImagePopup.images.length < 2;
    });
}

function changeLogbookImagePopup(step) {
    if (!activeLogbookImagePopup || activeLogbookImagePopup.images.length < 2) return;

    var count = activeLogbookImagePopup.images.length;
    activeLogbookImagePopup.index = (activeLogbookImagePopup.index + step + count) % count;
    renderLogbookImagePopup(step);
}

function openLogbookImagePopup(button) {
    var dialog = document.querySelector('[data-logbook-image-dialog]');
    var image = dialog && dialog.querySelector('[data-logbook-image-dialog-image]');
    if (!dialog || !image || typeof dialog.showModal !== 'function') return;

    var carousel = button.closest('[data-attachment-carousel]');
    var imageButtons = carousel
        ? Array.prototype.slice.call(carousel.querySelectorAll('[data-logbook-image-popup]'))
        : [button];
    var images = imageButtons.map(function (imageButton) {
        return {
            src: imageButton.dataset.imagePopupSrc,
            alt: imageButton.dataset.imagePopupAlt || ''
        };
    }).filter(function (imageData) {
        return imageData.src;
    });
    var currentIndex = imageButtons.indexOf(button);

    activeLogbookImagePopup = {
        images: images,
        index: Math.max(0, currentIndex)
    };

    if (!dialog.dataset.popupCloseBound) {
        dialog.dataset.popupCloseBound = 'true';
        dialog.addEventListener('close', function () {
            activeLogbookImagePopup = null;
            image.removeAttribute('src');
        });
    }

    renderLogbookImagePopup(0);
    dialog.showModal();
}

document.addEventListener('click', function (event) {
    var clickedSlide = event.target.closest ? event.target.closest('[data-carousel-slide]') : null;
    if (clickedSlide) {
        var stackCarousel = clickedSlide.closest('[data-attachment-carousel][data-carousel-stack]');
        if (stackCarousel && clickedSlide.dataset.carouselPosition !== 'top') {
            event.preventDefault();
            event.stopPropagation();
            updateStackCarousel(stackCarousel, parseInt(clickedSlide.dataset.carouselIndex, 10) || 0);

            return;
        }
    }

    var popupButton = event.target.closest ? event.target.closest('[data-logbook-image-popup]') : null;
    if (popupButton) {
        event.preventDefault();
        event.stopPropagation();
        openLogbookImagePopup(popupButton);

        return;
    }

    var imageDialog = document.querySelector('[data-logbook-image-dialog]');
    if (imageDialog && event.target === imageDialog) {
        imageDialog.close();

        return;
    }

    var closeButton = event.target.closest ? event.target.closest('[data-logbook-image-dialog-close]') : null;
    if (closeButton && imageDialog) {
        imageDialog.close();

        return;
    }

    var imageStepButton = event.target.closest ? event.target.closest('[data-logbook-image-step]') : null;
    if (imageStepButton && imageDialog && imageDialog.open) {
        event.preventDefault();
        event.stopPropagation();
        changeLogbookImagePopup(parseInt(imageStepButton.dataset.logbookImageStep, 10) || 1);

        return;
    }

    var button = event.target.closest ? event.target.closest('[data-carousel-step]') : null;
    if (!button) return;

    var carousel = button.closest('[data-attachment-carousel]');
    if (!carousel) return;

    var slides = Array.prototype.slice.call(carousel.querySelectorAll('[data-carousel-slide]'));
    if (slides.length < 2) return;

    var step = parseInt(button.dataset.carouselStep, 10) || 1;
    if (carousel.hasAttribute('data-carousel-stack')) {
        event.preventDefault();
        event.stopPropagation();

        var current = parseInt(carousel.dataset.carouselCurrentIndex, 10);
        if (!Number.isInteger(current)) current = 0;
        updateStackCarousel(carousel, current + step);

        return;
    }

    var visibleIndex = slides.findIndex(function (slide) { return !slide.classList.contains('hidden'); });
    if (visibleIndex < 0) visibleIndex = 0;

    var next = (visibleIndex + step + slides.length) % slides.length;
    slides.forEach(function (slide, index) {
        slide.classList.toggle('hidden', index !== next);
    });

    var counter = carousel.querySelector('[data-carousel-count]');
    if (counter) counter.textContent = (next + 1) + ' / ' + slides.length;
});

document.addEventListener('keydown', function (event) {
    var dialog = document.querySelector('[data-logbook-image-dialog]');
    if (!dialog || !dialog.open || !activeLogbookImagePopup) return;

    if (event.key === 'ArrowRight') {
        event.preventDefault();
        changeLogbookImagePopup(1);
    } else if (event.key === 'ArrowLeft') {
        event.preventDefault();
        changeLogbookImagePopup(-1);
    }
});
