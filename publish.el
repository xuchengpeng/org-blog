;;; publish.el --- Publish org blog.  -*- lexical-binding: t -*-

(set-charset-priority 'unicode)
(set-language-environment "UTF-8")
(set-default-coding-systems 'utf-8-unix)
(set-keyboard-coding-system 'utf-8-unix)
(set-terminal-coding-system 'utf-8-unix)
(setq-default buffer-file-coding-system 'utf-8-unix)
(setq default-process-coding-system '(utf-8-unix . utf-8-unix))
(setq default-input-method nil)
(setq system-time-locale "C")
(setq locale-coding-system 'utf-8)
(set-selection-coding-system 'utf-8)

(defvar +org-blog-root-dir
  (file-name-directory (or load-file-name buffer-file-name default-directory))
  "Root directory of the blog, where publish.el lives.")

(add-to-list 'load-path +org-blog-root-dir)

(require 'subr-x)
(require 'ox-publish)
(require 'htmlize)

(setq org-publish-timestamp-directory (expand-file-name ".org-timestamps/" +org-blog-root-dir)
      org-export-in-background t
      org-export-headline-levels 4
      org-export-with-section-numbers nil
      org-export-with-author nil
      org-export-with-priority t
      org-export-with-toc t
      org-export-time-stamp-file nil
      org-export-use-babel t
      org-html-checkbox-type 'html
      org-html-container-element "section"
      org-html-divs '((preamble  "header" "preamble")
                      (content   "main" "content")
                      (postamble "footer" "postamble"))
      org-html-doctype "html5"
      org-html-html5-fancy t
      org-html-htmlize-output-type 'css
      org-html-head-include-default-style nil
      org-html-head-include-scripts nil
      org-html-validation-link nil)

(defun +org-html-stable-ids-extract-value (datum)
  "Extract raw-value from a DATUM."
  (let ((value (or (org-element-property :raw-value datum)
                   (org-element-property-raw :value datum))))
    (unless (org-element-deferred-p value)
      value)))

(defun +org-html-stable-ids-extract-id (datum)
  "Extract a reference from a DATUM.

Return DATUM's `:CUSTOM_ID` if set, or generate a reference from its
`:raw-value` property.  If the DATUM does not have either, return
nil."
  (or
   (org-element-property :CUSTOM_ID datum)
   (let ((value (+org-html-stable-ids-extract-value datum)))
     (when value
       (+org-html-stable-ids-to-kebab-case value)))))

(defun +org-html-stable-ids-to-kebab-case (string)
  "Convert STRING to kebab-case."
  (downcase
   (string-trim
    (replace-regexp-in-string "[^A-Za-z0-9\u4e00-\u9fa5]+" "-" string)
    "-" "-")))

(defun +org-export-stable-ids-get-reference (datum info)
  "Return a reference for DATUM with INFO.

    Raise an error if the ID was used in the document before."
  (let ((cache (plist-get info :internal-references))
        (id (+org-html-stable-ids-extract-id datum)))
    (or (car (rassq datum cache))
        (if (assoc id cache)
            (user-error "Duplicate ID: %s in %s" id (plist-get info :input-file))
          (when id
            (push (cons id datum) cache)
            (plist-put info :internal-references cache)
            id)))))

(defun +org-html-stable-ids-reference (datum info &optional named-only)
  "Call `org-export-get-reference` to get a reference for DATUM with INFO.

If `NAMED-ONLY` is non-nil, return nil."
  (unless named-only
    (org-export-get-reference datum info)))

(advice-add #'org-export-get-reference :override #'+org-export-stable-ids-get-reference)
(advice-add #'org-html--reference :override #'+org-html-stable-ids-reference)

(defun +org-blog-html-escape (string)
  "Escape STRING for use in HTML."
  (replace-regexp-in-string
   "[&<>\"']"
   (lambda (match)
     (pcase match
       ("&" "&amp;")
       ("<" "&lt;")
       (">" "&gt;")
       ("\"" "&quot;")
       ("'" "&#39;")))
   (or string "")))

(defvar +org-blog-site-url "https://xuchengpeng.cn"
  "Absolute URL of the published site, without trailing slash.")

(defvar +org-blog-site-title "Chuck"
  "Site title used in the Atom feed.")

(defvar +org-blog-site-description "Personal website, powered by Emacs & Org mode."
  "Site description used in the Atom feed.")

(defvar +org-blog-feed-limit 20
  "Maximum number of posts included in the Atom feed.")

(defun +org-blog-post-url (post)
  "Return the public URL for POST."
  (plist-get post :url))

(defun +org-blog-tag-url (tag)
  "Return the public URL for TAG."
  (format "/tags/%s.html" (+org-html-stable-ids-to-kebab-case tag)))

(defun +org-blog-post-link (post)
  "Return the absolute URL for POST."
  (concat +org-blog-site-url (+org-blog-post-url post)))

(defun +org-blog-generate-atom-feed (posts base-dir)
  "Generate an Atom 1.0 feed from POSTS into BASE-DIR.

POSTS is the post plist list built in `+org-blog-pages-prepare',
sorted from oldest to newest.  Write `atom.xml' with the most recent
`+org-blog-feed-limit' posts and return its file name."
  (let* ((entries (seq-take (reverse posts) +org-blog-feed-limit))
         (feed-updated (plist-get (car entries) :date))
         (file (expand-file-name "atom.xml" base-dir)))
    (make-directory base-dir t)
    (with-temp-file file
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
              "<feed xmlns=\"http://www.w3.org/2005/Atom\">\n"
              (format "  <title>%s</title>\n" (+org-blog-html-escape +org-blog-site-title))
              (format "  <subtitle>%s</subtitle>\n" (+org-blog-html-escape +org-blog-site-description))
              (format "  <id>%s/</id>\n" +org-blog-site-url)
              (when feed-updated
                (format "  <updated>%s</updated>\n"
                        (format-time-string "%Y-%m-%dT%H:%M:%SZ" feed-updated t)))
              (format "  <link href=\"%s/\" rel=\"alternate\" type=\"text/html\"/>\n" +org-blog-site-url)
              (format "  <link href=\"%s/atom.xml\" rel=\"self\" type=\"application/atom+xml\"/>\n" +org-blog-site-url)
              "  <author><name>Chuck</name></author>\n")
      (dolist (post entries)
        (let ((link (+org-blog-post-link post))
              (date (plist-get post :date))
              (description (plist-get post :description)))
          (insert "  <entry>\n"
                  (format "    <title>%s</title>\n" (+org-blog-html-escape (plist-get post :title)))
                  (format "    <id>%s</id>\n" link)
                  (format "    <link href=\"%s\" rel=\"alternate\" type=\"text/html\"/>\n" link)
                  (format "    <published>%s</published>\n"
                          (format-time-string "%Y-%m-%dT%H:%M:%SZ" date t))
                  (format "    <updated>%s</updated>\n"
                          (format-time-string "%Y-%m-%dT%H:%M:%SZ" date t))
                  (mapconcat
                   (lambda (tag)
                     (format "    <category term=\"%s\"/>\n" (+org-blog-html-escape tag)))
                   (plist-get post :tags)
                   "")
                  (if (org-string-nw-p description)
                      (format "    <summary>%s</summary>\n" (+org-blog-html-escape description))
                    "")
                  "  </entry>\n")))
      (insert "</feed>\n"))
    file))

(defun +org-blog-post-entry (post)
  "Return an HTML string for POST as a post entry."
  (let* ((title (plist-get post :title))
         (date (plist-get post :date))
         (description (plist-get post :description))
         (tags (plist-get post :tags))
         (url (+org-blog-html-escape (+org-blog-post-url post)))
         (tags-html
          (mapconcat
           (lambda (tag)
             (format "<a class=\"post-entry-tag\" href=\"%s\">%s</a>"
                     (+org-blog-html-escape (+org-blog-tag-url tag))
                     (+org-blog-html-escape tag)))
           tags
           "\n")))
    (concat
     "<div class=\"post-entry\">\n"
     (format "<h3 class=\"post-entry-title\"><a href=\"%s\">%s</a></h3>\n"
             url
             (+org-blog-html-escape title))
     "<div class=\"post-entry-meta\">\n"
     (format "<time class=\"post-entry-date\" datetime=\"%s\">%s</time>\n"
             (format-time-string "%Y-%m-%d" date)
             (format-time-string "%b %d, %Y" date))
     (if (org-string-nw-p tags-html)
         (format "<span class=\"post-entry-tags\">\n%s\n</span>\n" tags-html)
       "")
     "</div>\n"
     (format "<p class=\"post-entry-summary\">%s</p>\n"
             (+org-blog-html-escape description))
     "</div>\n")))

(defun +org-blog-post-entries (posts)
  "Return an Org export block containing POSTS as post entries."
  (concat
   "#+begin_export html\n"
   "<div class=\"post-entries\">\n"
   (mapconcat #'+org-blog-post-entry posts "\n")
   "</div>\n"
   "#+end_export\n"))

(defun +org-blog-pages-prepare (project)
  "Generate posts and tags page for all posts.

PROJECT is the property list of the project being prepared."
  (message "Preparation for blog-pages")
  (let* ((pages-project (assoc "blog-pages" org-publish-project-alist))
         (base-dir (expand-file-name (plist-get project :base-directory)))
         (posts-dir (expand-file-name "posts" base-dir))
         (tags-dir (expand-file-name "tags" base-dir))
         (posts-page (expand-file-name "index.org" posts-dir))
         (t-table (make-hash-table :test #'equal))
         (y-table (make-hash-table :test #'equal))
         (posts (sort (seq-keep
                       (lambda (file)
                         (unless (equal posts-page file)
                           (list :tags (or (ensure-list
                                            (org-publish-find-property file :filetags pages-project))
                                           '("Untagged"))
                                 :description (or (org-publish-find-property file :description pages-project 'html) "")
                                 :url (format "/%s.html" (file-name-sans-extension (file-relative-name file base-dir)))
                                 :date (org-publish-find-date file pages-project)
                                 :title (org-publish-find-title file pages-project))))
                       (directory-files-recursively posts-dir "\\.org$"))
                      (lambda (a b)
                        (time-less-p (plist-get a :date) (plist-get b :date))))))
    (dolist (post posts)
      (dolist (tag (plist-get post :tags))
        (push post (gethash tag t-table)))
      (let ((year (format-time-string "%Y" (plist-get post :date))))
        (push post (gethash year y-table))))
    (message "Generating Atom feed")
    (+org-blog-generate-atom-feed posts base-dir)
    (message "Generating recent posts")
    (with-temp-file (expand-file-name "recent-posts.inc" base-dir)
      (insert (+org-blog-post-entries (seq-take (reverse posts) 10))))
    (message "Generating posts page")
    (with-temp-file posts-page
      (insert "#+TITLE: Posts\n"
              "#+OPTIONS: toc:nil date:nil\n"
              "#+PAGEFIND_IGNORE: t\n\n")
      (dolist (year (sort (hash-table-keys y-table) #'string>))
        (insert (format "\n* %s\n\n" year))
        (insert (+org-blog-post-entries (gethash year y-table)))
        (insert "\n")))
    (message "Generating tags page")
    (dolist (tag (hash-table-keys t-table))
      (with-temp-file (expand-file-name
                       (format "%s.org" (+org-html-stable-ids-to-kebab-case tag))
                       tags-dir)
        (insert "#+TITLE: Tag: " tag "\n"
                "#+OPTIONS: toc:nil date:nil\n"
                "#+PAGEFIND_IGNORE: t\n\n")
        (insert (+org-blog-post-entries (gethash tag t-table)))))
    (with-temp-file (expand-file-name "index.org" tags-dir)
      (insert "#+TITLE: Tags\n"
              "#+OPTIONS: toc:nil date:nil\n"
              "#+PAGEFIND_IGNORE: t\n\n"
              "#+begin_export html\n"
              "<div class=\"tag-list\">\n")
      (dolist (tag (sort (hash-table-keys t-table) #'string<))
        (insert (format "<a class=\"tag-item\" href=\"%s\">\n<span class=\"tag-name\">%s</span>\n<span class=\"tag-count\">%d</span>\n</a>\n"
                        (+org-blog-html-escape (+org-blog-tag-url tag))
                        (+org-blog-html-escape tag)
                        (length (gethash tag t-table)))))
      (insert "</div>\n"
              "#+end_export\n"))))

(defun +org-blog-file-contents (file)
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(defvar +org-html-head (+org-blog-file-contents (expand-file-name "html/head.html" +org-blog-root-dir)))
(defvar +org-html-header (+org-blog-file-contents (expand-file-name "html/header.html" +org-blog-root-dir)))
(defvar +org-html-footer (+org-blog-file-contents (expand-file-name "html/footer.html" +org-blog-root-dir)))

(defun +org-html-toc (depth info)
  "Build a collapsible table of contents as a details element.
DEPTH is an integer specifying the depth of the table.  INFO is
a plist used as a communication channel.

Return the table of contents as a string, or nil."
  (when-let* ((toc-entries
               (mapcar (lambda (headline)
                         (cons (org-html--format-toc-headline headline info)
                               (org-export-get-relative-level headline info)))
                       (org-export-collect-headlines info depth))))
    (format "<nav>\n<details id=\"table-of-contents\" role=\"doc-toc\">\n<summary>%s</summary>\n<div id=\"text-table-of-contents\" role=\"doc-toc\">\n%s\n</div>\n</details>\n</nav>\n"
            (org-html--translate "Table of Contents" info)
            (org-html--toc-text toc-entries))))

(org-export-define-derived-backend '+org-html 'html
  :translate-alist '((template . +org-html-template)
                     (inner-template . +org-html-inner-template))
  :options-alist '((:pagefind-ignore "PAGEFIND_IGNORE" nil nil)))

(defun +org-html-template (contents info)
  "Return complete document string after HTML conversion.
CONTENTS is the transcoded contents string.  INFO is a plist
holding export options."
  (concat
   "<!DOCTYPE html>\n"
   (format "<html lang=\"%s\" class=\"scroll-smooth\">\n" (plist-get info :language))
   "<head>\n"
   "<meta charset=\"utf-8\">\n"
   "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n"
   (format "<title>%s</title>\n" (org-export-data (plist-get info :title) info))
   (let ((description (plist-get info :description)))
     (when (org-string-nw-p description)
       (format "<meta name=\"description\" content=\"%s\"/>\n" (org-html-encode-plain-text description))))
   (when-let* ((keywords (plist-get info :filetags)))
     (format "<meta name=\"keywords\" content=\"%s\"/>\n" (org-html-encode-plain-text (string-join keywords ","))))
   +org-html-head
   (when (and (memq (plist-get info :with-latex) '(mathjax t))
              (org-element-map (plist-get info :parse-tree) '(latex-fragment latex-environment) #'identity info t nil t))
     "<script id=\"MathJax-script\" async src=\"https://cdn.jsdelivr.net/npm/mathjax@4/tex-mml-chtml.js\"></script>\n")
   "</head>\n"
   "<body>\n"
   "<header class=\"header\">\n"
   +org-html-header
   "</header>\n"
   contents
   "<footer class=\"footer\">\n"
   +org-html-footer
   "</footer>\n"
   "</body>\n"
   "</html>"))

(defun +org-html-inner-template (contents info)
  "Return body of document string after HTML conversion.
CONTENTS is the transcoded contents string.  INFO is a plist
holding export options."
  (concat
   ;; Pages without data-pagefind-body are skipped by Pagefind
   ;; entirely (as long as any other page carries the marker).
   (format "<main class=\"main\"%s>\n"
           (if (plist-get info :pagefind-ignore) "" " data-pagefind-body"))
   "<article class=\"article\">\n"
   (when (plist-get info :with-title)
     (concat
      "<div class=\"article-header\">\n"
      (format "<h1 class=\"article-title\">%s</h1>\n"
              (org-export-data (plist-get info :title) info))
      (when-let* ((meta (concat
                         (when (plist-get info :with-date)
                           (format "<span>%s</span>\n"
                                   (org-export-data (org-export-get-date info "%b %d, %Y") info)))
                         (when-let* ((tags (plist-get info :filetags)))
                           (format "<span class=\"article-tags\">\n%s\n</span>\n"
                                   (mapconcat
                                    #'(lambda (key)
                                        (format "<a href=\"/tags/%s.html\">%s</a>"
                                                (+org-html-stable-ids-to-kebab-case key)
                                                key))
                                    tags
                                    "\n"))))))
        (when (org-string-nw-p meta)
          (format "<div class=\"article-meta\">%s</div>\n" meta)))
      "</div>\n"))
   "<div class=\"article-content\">\n"
   (when-let* ((depth (plist-get info :with-toc)))
     (+org-html-toc depth info))
   "<div class=\"content\">\n"
   contents
   (org-html-footnote-section info)
   "</div>\n"
   "</div>\n"
   "</article>\n"
   "</main>\n"))

(defun +org-html-publish-to-html (plist filename pub-dir)
  "Publish an org file to HTML.

FILENAME is the filename of the Org file to be published.  PLIST
is the property list for the given project.  PUB-DIR is the
publishing directory.

Return output file name."
  (org-publish-org-to '+org-html filename ".html" plist pub-dir))

(setq org-publish-project-alist
      `(("blog-pages"
         :base-directory ,(expand-file-name "org" +org-blog-root-dir)
         :base-extension "org"
         :recursive t
         :preparation-function +org-blog-pages-prepare
         :publishing-function +org-html-publish-to-html
         :publishing-directory ,(expand-file-name "public" +org-blog-root-dir)
         :auto-sitemap nil)
        ("blog-static"
         :base-directory ,(expand-file-name "org" +org-blog-root-dir)
         :base-extension "js\\|css\\|jpg\\|png\\|svg\\|gif\\|webp\\|ico\\|txt\\|webmanifest\\|woff2\\|xml"
         :recursive t
         :publishing-function org-publish-attachment
         :publishing-directory ,(expand-file-name "public" +org-blog-root-dir))
        ("blog" :components ("blog-pages" "blog-static"))))

(org-publish "blog")
