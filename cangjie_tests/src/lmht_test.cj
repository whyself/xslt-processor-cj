package xslt_processor_tests

import std.fs.*
import xslt_processor.*

private func testReadLmhtFixture(name: String): String {
    String.fromUtf8(File.readFrom("testdata/lmht/${name}"))
}

@Test
class HtmlToLmhtTests {
    let stylesheet = testReadLmhtFixture("html-to-lmht.xsl")

    @TestCase
    func trivial() {
        let input = #"<!DOCTYPE html><html lang="en"><head>
            <meta name="description" content="LMHT">
            <meta name="keywords" content="HTML, LMHT, Desenvolvimento, Web">
            <meta name="author" content="Leonel Sanches da Silva">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>About - Simple Blog Template</title>
            <link href="css/bootstrap.min.css" rel="stylesheet">
            <link href="css/simple-blog-template.css" rel="stylesheet">
            </head><body><p class="anything">This is a paragraph with a class</p></body></html>"#
        let expected = "<lmht><cabeça>" + "<meta nome=\"description\" conteúdo=\"LMHT\"/>" +
            "<meta nome=\"keywords\" conteúdo=\"HTML, LMHT, Desenvolvimento, Web\"/>" +
            "<meta nome=\"author\" conteúdo=\"Leonel Sanches da Silva\"/>" +
            "<meta nome=\"viewport\" conteúdo=\"width=device-width, initial-scale=1.0\"/>" +
            "<título>About - Simple Blog Template</título>" +
            "<recurso destino=\"css/bootstrap.min.css\" tipo=\"stylesheet\"/>" +
            "<recurso destino=\"css/simple-blog-template.css\" tipo=\"stylesheet\"/>" +
            "</cabeça><corpo><parágrafo classe=\"anything\">" +
            "This is a paragraph with a class</parágrafo></corpo></lmht>"
        @Expect(processXslt(input, stylesheet), expected)
    }

    @TestCase
    func issue2() {
        let input = ##"<!DOCTYPE html><html lang="pt-BR"><body>
            <h1><a href="#">Delégua Blog</a></h1><nav><ul>
            <li><a href="#">Início</a></li><li><a href="#">Sobre</a></li>
            <li><a href="#">Contato</a></li></ul></nav></body></html>"##
        let expected = "<lmht><corpo><título1><ligação destino=\"#\">Delégua Blog</ligação></título1>" +
            "<navegação><lista-simples><item-lista><ligação destino=\"#\">Início</ligação></item-lista>" +
            "<item-lista><ligação destino=\"#\">Sobre</ligação></item-lista>" +
            "<item-lista><ligação destino=\"#\">Contato</ligação></item-lista>" +
            "</lista-simples></navegação></corpo></lmht>"
        @Expect(processXslt(input, stylesheet), expected)
    }

    @TestCase
    func issue3() {
        let input = #"<!DOCTYPE html><html lang="pt-BR"><head>
            <meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>Blog Simples</title></head><body><div class="container main-content">
            <div class="post"><h2>Título da Postagem 1</h2>
            <p>Publicado em 2 de julho de 2024</p>
            <p>Conteúdo da postagem 1. Este é um exemplo de conteúdo para uma postagem de blog. Você pode adicionar mais postagens conforme necessário.</p></div>
            <div class="post"><h2>Título da Postagem 2</h2>
            <p>Publicado em 1 de julho de 2024</p>
            <p>Conteúdo da postagem 2. Este é outro exemplo de conteúdo para uma postagem de blog.</p>
            </div></div></body></html>"#
        let expected = "<lmht><cabeça><meta codificação=\"UTF-8\"/>" +
            "<meta nome=\"viewport\" conteúdo=\"width=device-width, initial-scale=1.0\"/>" +
            "<título>Blog Simples</título></cabeça><corpo><divisão classe=\"container main-content\">" +
            "<divisão classe=\"post\"><título2>Título da Postagem 1</título2>" +
            "<parágrafo>Publicado em 2 de julho de 2024</parágrafo>" +
            "<parágrafo>Conteúdo da postagem 1. Este é um exemplo de conteúdo para uma postagem de blog. " +
            "Você pode adicionar mais postagens conforme necessário.</parágrafo></divisão>" +
            "<divisão classe=\"post\"><título2>Título da Postagem 2</título2>" +
            "<parágrafo>Publicado em 1 de julho de 2024</parágrafo>" +
            "<parágrafo>Conteúdo da postagem 2. Este é outro exemplo de conteúdo para uma postagem de blog." +
            "</parágrafo></divisão></divisão></corpo></lmht>"
        @Expect(processXslt(input, stylesheet), expected)
    }
}

@Test
class LmhtToHtmlTests {
    let stylesheet = testReadLmhtFixture("lmht-to-html.xsl")

    @TestCase
    func trivial() {
        let input = "<lmht><cabeca><titulo>Teste</titulo></cabeca><corpo>Teste</corpo></lmht>"
        @Expect(processXslt(input, stylesheet),
            "<html><head><title>Teste</title></head><body>Teste</body></html>")
    }

    @TestCase
    func forEachBug() {
        let input = #"<lmht><cabeça>
            <meta nome="description" conteudo="LMHT"></meta>
            <meta nome="keywords" conteudo="HTML, LMHT, Desenvolvimento, Web"></meta>
            <meta nome="author" conteudo="Leonel Sanches da Silva"></meta>
            <meta nome="viewport" conteudo="width=device-width, initial-scale=1.0"></meta>
            <titulo>Meu blog</titulo><recurso tipo="stylesheet" destino="/publico/css/teste.css"></recurso>
            </cabeça><corpo><artigo><titulo1>Meu primeiro artigo</titulo1>
            <p>Este é meu primeiro artigo.</p></artigo></corpo></lmht>"#
        let expected = "<html><head><meta name=\"description\" content=\"LMHT\">" +
            "<meta name=\"keywords\" content=\"HTML, LMHT, Desenvolvimento, Web\">" +
            "<meta name=\"author\" content=\"Leonel Sanches da Silva\">" +
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">" +
            "<title>Meu blog</title><link rel=\"stylesheet\" href=\"/publico/css/teste.css\">" +
            "</head><body><article><h1>Meu primeiro artigo</h1>" +
            "<p>Este é meu primeiro artigo.</p></article></body></html>"
        @Expect(processXslt(input, stylesheet, selfClosingTags: false), expected)
    }

    @TestCase
    func issue80() {
        let input = "<lmht><cabeca><titulo>Listagem de clientes</titulo></cabeca><corpo>" +
            "<titulo1>Clientes</titulo1><tabela><cabeca-tabela><linha><celula>Id</celula>" +
            "<celula>Nome</celula></linha></cabeca-tabela><corpo-tabela><linha><celula>1</celula>" +
            "<celula>Italo</celula></linha><linha><celula>2</celula><celula>Leonel</celula>" +
            "</linha></corpo-tabela></tabela></corpo></lmht>"
        @Expect(processXslt(input, stylesheet, selfClosingTags: false).isEmpty(), false)
    }

    @TestCase
    func formFieldset() {
        let input = #"<lmht><cabeça><título>Editar Artigo</título></cabeça><corpo>
            <titulo1>Editar Artigo</titulo1>
            <formulário método="POST" ação="/artigos/{{id}}/editar"><campos>
            <campo tipo="escondido" id="id"/><etiqueta para="id">id</etiqueta>
            <campo tipo="texto" id="id" valor="{{id}}"/><etiqueta para="titulo">titulo</etiqueta>
            <campo tipo="texto" id="titulo" valor="{{titulo}}"/><etiqueta para="conteudo">conteudo</etiqueta>
            <campo tipo="texto" id="conteudo" valor="{{conteudo}}"/>
            <campo tipo="enviar" valor="Atualizar"/></campos></formulário></corpo></lmht>"#
        @Expect(processXslt(input, stylesheet, selfClosingTags: false).isEmpty(), false)
    }
}
