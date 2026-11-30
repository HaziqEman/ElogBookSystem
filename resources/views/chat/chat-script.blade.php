<script>
    (function() {
        var lifecycle = window.__chatFitLifecycle;
        if (!lifecycle) {
            lifecycle = {
                root: null,
                cleanup: null,
                stop: function() {
                    if (this.cleanup) this.cleanup();
                    this.cleanup = null;
                    this.root = null;
                },
                start: function() {
                    var root = document.getElementById('cm-root');
                    if (!root) {
                        this.stop();
                        return;
                    }
                    if (this.root === root && this.cleanup) return;
                    this.stop();
                    this.root = root;

                    var main = root.closest('main');
                    var timers = [];
                    var observer = null;
                    var active = true;

                    function setH(height) {
                        root.style.setProperty('--cm-fit-h', Math.max(360, Math.floor(height)) + 'px');
                    }

                    function fit() {
                        if (!active || !root.isConnected) return;
                        var viewportHeight = window.visualViewport ? window.visualViewport.height : window.innerHeight;
                        var edge = main ? Math.min(viewportHeight, main.getBoundingClientRect().bottom) : viewportHeight;
                        var gap = window.innerWidth >= 768 ? 16 : 8;
                        var height = edge - root.getBoundingClientRect().top - gap;
                        setH(height);

                        var overflow = root.getBoundingClientRect().bottom - (edge - gap);
                        if (Math.abs(overflow) > 1) setH(height - overflow);
                    }

                    function cleanup() {
                        active = false;
                        window.removeEventListener('resize', fit);
                        window.removeEventListener('load', fit);
                        if (window.visualViewport) window.visualViewport.removeEventListener('resize', fit);
                        if (observer) observer.disconnect();
                        timers.forEach(clearTimeout);
                    }

                    window.addEventListener('resize', fit);
                    window.addEventListener('load', fit);
                    if (window.visualViewport) window.visualViewport.addEventListener('resize', fit);
                    if (document.fonts && document.fonts.ready) document.fonts.ready.then(fit);
                    if (window.ResizeObserver) {
                        observer = new ResizeObserver(fit);
                        if (main) observer.observe(main);
                        observer.observe(document.body);
                    }
                    fit();
                    [100, 300, 800, 1500].forEach(function(delay) {
                        timers.push(setTimeout(fit, delay));
                    });
                    this.cleanup = cleanup;
                }
            };
            window.__chatFitLifecycle = lifecycle;
            document.addEventListener('livewire:navigating', function() {
                lifecycle.stop();
            });
            document.addEventListener('livewire:navigated', function() {
                lifecycle.start();
            });
        }
        lifecycle.start();
    })();
</script>
